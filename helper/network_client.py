"""Run the unprivileged Network companion while DMS is loaded. Depends on Linux netlink and SQLite."""

from contextlib import closing
from dataclasses import replace
import errno
import fcntl
import os
from pathlib import Path
import select
import signal
import socket
import sys
import time

from network_linux import (
    ATTR_IFTYPE, ATTR_WIPHY, IFF_LOWER_UP, IFF_UP, IFLA_IFNAME, IFTYPE_STATION, LINK_HEADER,
    NLMSG_OVERRUN, RTM_DELLINK, RTM_GETLINK, RTM_NEWLINK, RTMGRP_LINK, Netlink, Wifi,
    integer, link_message, link_snapshot,
)
from network_record import InterfaceSample, Recorder, SAMPLE_SECONDS, Stamp
from store import archive_path, connect


class Monitor:
    def __init__(self):
        self.boot = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        self.route = Netlink(socket.NETLINK_ROUTE)
        try:
            self.events = Netlink(socket.NETLINK_ROUTE, RTMGRP_LINK, listening=True)
        except OSError:
            self.route.close()
            raise
        self.wifi = None
        self.wifi_retry = 0
        self.links = {}
        self.associations = {}
        self.disconnected = {}

    def close(self):
        self.route.close()
        self.events.close()
        if self.wifi:
            self.wifi.close()

    def configure_wifi(self):
        if not self.wifi and time.monotonic() >= self.wifi_retry:
            try:
                self.wifi = Wifi()
            except OSError:
                # A radio or its kernel module may appear after DMS starts.
                self.wifi_retry = time.monotonic() + 15

    def route_events(self):
        deleted, down, changed = set(), set(), False
        for (kind, _, _, _), payload in self.events.events():
            if kind == NLMSG_OVERRUN:
                raise OSError(errno.ENOBUFS, "Lost link events")
            if kind not in (RTM_NEWLINK, RTM_DELLINK):
                continue
            index, flags, fields = link_message(payload)
            old = self.links.get(index)
            carrier = bool(flags & IFF_UP and flags & IFF_LOWER_UP)
            name = fields.get(IFLA_IFNAME)
            if kind == RTM_DELLINK:
                deleted.add(index)
            elif old and old.carrier and not carrier:
                down.add(index)
            changed |= not old or old.carrier != carrier or bool(name and os.fsdecode(name.rstrip(b"\0")) != old.name)
        return deleted, down, changed or bool(deleted)

    def drain(self):
        deleted, down, changed = self.route_events()
        wifi = list(self.wifi.events()) if self.wifi else []
        return deleted, down, wifi, changed or bool(wifi)

    def snapshot(self):
        payloads = self.route.request(RTM_GETLINK, LINK_HEADER.pack(0, 0, 0, 0, 0, 0), dump=True)
        links = link_snapshot(payloads, self.boot)
        wifi_links = {}
        if self.wifi:
            try:
                wifi_links = self.wifi.interfaces()
            except OSError:
                self.wifi.close()
                self.wifi = None
                self.wifi_retry = time.monotonic() + 15

        associations, radios = {}, set()
        for index, link in sorted(links.items()):
            fields = wifi_links.get(index)
            station = integer(fields.get(ATTR_IFTYPE, b""), 4) == IFTYPE_STATION if fields is not None else None
            phy = integer(fields.get(ATTR_WIPHY, b""), 4) if fields is not None else None
            radio = link.radio or (phy if phy is not None else link.identity)
            if fields is not None and link.kind != "wifi":
                link = replace(link, kind="wifi")
            if link.kind == "wifi" and link.physical:
                if station is False or radio in radios:
                    link = replace(link, physical=False, identity=f"{self.boot}|{index}|{link.identity}")
                else:
                    radios.add(radio)
            links[index] = link
            if station:
                association = self.wifi.association(index, fields)
                if association:
                    associations[index] = association
        state = "wifi_unavailable" if not self.wifi and any(link.kind == "wifi" for link in links.values()) else "ready"
        return links, associations, state

    def read(self, deleted, down, events):
        # If the kernel changes state mid-dump, retry with the event included in the boundary.
        for _ in range(3):
            links, associations, state = self.snapshot()
            more_deleted, more_down, more_events, changed = self.drain()
            deleted |= more_deleted
            down |= more_down
            events.extend(more_events)
            if not changed:
                break
        else:
            raise OSError(errno.EAGAIN, "Links changed during sampling")
        by_index = {}
        for event in events:
            by_index.setdefault(event.index, []).append(event)
        samples = {}
        self.disconnected = {index: state for index, state in self.disconnected.items() if index in links}
        for index, link in links.items():
            association = associations.get(index)
            old = self.associations.get(index)
            broke = index in deleted or (index in down and (not old or not association or association.ssid != old.ssid))
            connected = False
            for event in by_index.get(index, ()):
                if event.kind == "disconnect" and (not event.bssid or not old or not old.bssid or event.bssid == old.bssid):
                    broke, connected = True, False
                    last_association = old or association
                    if last_association and (not event.bssid or not last_association.bssid
                                             or event.bssid == last_association.bssid):
                        self.disconnected[index] = last_association
                if event.kind in ("connect", "associate", "roam") and association:
                    matches = (not event.ssid or event.ssid == association.ssid) and (
                        not event.bssid or not association.bssid or event.bssid == association.bssid)
                    if matches:
                        self.disconnected.pop(index, None)
                        connected |= event.kind in ("connect", "associate") or bool(old and old.ssid != association.ssid)
                    elif not event.ssid or event.ssid != association.ssid:
                        # This event describes an intermediate association whose bytes cannot be allocated.
                        broke, connected = True, False
            previous_disconnect = self.disconnected.get(index)
            if previous_disconnect and association and previous_disconnect.ssid == association.ssid and (
                    not previous_disconnect.bssid or not association.bssid or previous_disconnect.bssid == association.bssid):
                association = None
                associations.pop(index, None)
            else:
                self.disconnected.pop(index, None)
            samples[index] = InterfaceSample(link, association, broke, connected, index in deleted)
        self.links, self.associations = links, associations
        return samples, state

    def wait(self, seconds):
        sockets = [self.events.socket]
        if self.wifi:
            sockets.append(self.wifi.listener.socket)
        select.select(sockets, [], [], max(0, seconds))


def collect(recorder, monitor, stopping):
    deadline = 0
    last_sample = None
    while not stopping():
        monitor.configure_wifi()
        monitor.wait(deadline - time.monotonic())
        try:
            deleted, down, events, changed = monitor.drain()
            stamp = Stamp.now()
            if not changed and time.monotonic() < deadline and last_sample and stamp.elapsed_from(last_sample) is not None:
                continue
            samples, state = monitor.read(deleted, down, events)
            stamp = Stamp.now()
            gap = last_sample is not None and stamp.elapsed_from(last_sample) is None
            # Event notifications queued through suspend or another gap cannot prove an observed start.
            if gap:
                samples = {index: replace(sample, connected=False) for index, sample in samples.items()}
            recorder.sample(stamp, samples, state=state, gap=gap)
        except (OSError, ValueError, KeyError) as error:
            print(f"Digital Activity Network: {error}", file=sys.stderr)
            stamp = Stamp.now()
            recorder.sample(stamp, {}, state="unavailable", gap=True)
        last_sample = stamp
        deadline = time.monotonic() + SAMPLE_SECONDS
        print("sample", flush=True)


def main():
    os.umask(0o077)
    path = archive_path()
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    stopping = False

    def stop(*_):
        nonlocal stopping
        stopping = True

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    try:
        with (path.parent / "network.lock").open("a") as lock:
            # One client per archive keeps interface baselines and open sessions single-writer.
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with closing(connect(path)) as db:
                with closing(Recorder(db)) as recorder, closing(Monitor()) as monitor:
                    collect(recorder, monitor, lambda: stopping)
    except (OSError, ValueError) as error:
        if not isinstance(error, BrokenPipeError) and getattr(error, "errno", None) != errno.EAGAIN:
            print(f"Digital Activity Network: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
