"""Read Linux link counters and Wi-Fi associations through unprivileged netlink sockets."""

from dataclasses import dataclass
import errno
import os
import sys
from pathlib import Path
import socket
import struct
import time


# ============================================================
# Linux netlink wire format
# ============================================================

NL_HEADER = struct.Struct("=IHHII")
ATTR_HEADER = struct.Struct("=HH")
LINK_HEADER = struct.Struct("=BBHiII")
GENL_HEADER = struct.Struct("=BBH")
NETLINK_GENERIC = 16
SOL_NETLINK = 270
NETLINK_ADD_MEMBERSHIP = 1
NLMSG_ERROR, NLMSG_DONE, NLMSG_OVERRUN = 2, 3, 4
NLM_F_REQUEST, NLM_F_DUMP, NLM_F_DUMP_INTR = 1, 0x300, 0x10
RTM_NEWLINK, RTM_DELLINK, RTM_GETLINK = 16, 17, 18
RTMGRP_LINK = 1
IFLA_ADDRESS, IFLA_IFNAME, IFLA_LINK = 1, 3, 5
IFLA_LINKINFO, IFLA_STATS64, IFLA_PERM_ADDRESS = 18, 23, 54
IFLA_INFO_KIND = 1
IFF_UP, IFF_LOOPBACK, IFF_LOWER_UP = 1, 8, 0x10000

CTRL_ID, CTRL_GETFAMILY, CTRL_FAMILY_ID, CTRL_FAMILY_NAME, CTRL_GROUPS = 16, 3, 1, 2, 7
CTRL_GROUP_NAME, CTRL_GROUP_ID = 1, 2
GET_INTERFACE, NEW_INTERFACE, DEL_INTERFACE, GET_SCAN = 5, 7, 8, 32
ASSOCIATE, DEAUTHENTICATE, DISASSOCIATE, CONNECT, ROAM, DISCONNECT = 38, 39, 40, 46, 47, 48
ATTR_WIPHY, ATTR_IFINDEX, ATTR_IFTYPE, ATTR_MAC = 1, 3, 5, 6
ATTR_BSS, ATTR_FRAME, ATTR_SSID, ATTR_STATUS_CODE = 47, 51, 52, 72
BSS_BSSID, BSS_INFORMATION_ELEMENTS, BSS_STATUS, BSS_BEACON_IES = 1, 6, 9, 11
BSS_ASSOCIATED, IFTYPE_STATION = 1, 2


def records(data, header):
    offset = 0
    while offset + header.size <= len(data):
        size, *fields = header.unpack_from(data, offset)
        if size < header.size or offset + size > len(data):
            raise OSError(errno.EPROTO, "Invalid netlink record")
        yield fields, data[offset + header.size:offset + size]
        offset += (size + 3) & ~3


def attributes(data):
    return {kind & 0x3fff: value for (kind,), value in records(data, ATTR_HEADER)}


def integer(data, size):
    return int.from_bytes(data, byteorder=sys.byteorder) if len(data) == size else None


def attr(kind, value):
    length = len(value) + ATTR_HEADER.size
    return ATTR_HEADER.pack(length, kind) + value + bytes(-length % 4)


def receive(sock, nonblocking=False):
    result, _, flags, sender = sock.recvmsg(1024 * 1024, 0, socket.MSG_DONTWAIT if nonblocking else 0)
    if flags & socket.MSG_TRUNC:
        raise OSError(errno.ENOBUFS, "Truncated netlink datagram")
    if sender[0] != 0:
        return ()
    return records(result, NL_HEADER)


class Netlink:
    def __init__(self, protocol, groups=0, *, listening=False):
        self.socket = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, protocol)
        try:
            self.socket.settimeout(0 if listening else 1)
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 256 * 1024)
            self.socket.bind((0, groups))
        except OSError:
            self.close()
            raise
        self.sequence = 0

    def close(self):
        self.socket.close()

    def request(self, family, body, dump=False):
        self.sequence += 1
        flags = NLM_F_REQUEST | (NLM_F_DUMP if dump else 0)
        self.socket.sendto(NL_HEADER.pack(NL_HEADER.size + len(body), family, flags, self.sequence, 0) + body, (0, 0))
        deadline = time.monotonic() + 1
        result = []
        while time.monotonic() < deadline:
            for (kind, flags, sequence, _), payload in receive(self.socket):
                if sequence != self.sequence:
                    continue
                if flags & NLM_F_DUMP_INTR or kind == NLMSG_OVERRUN:
                    raise OSError(errno.ENOBUFS, "Interrupted netlink dump")
                if kind in (NLMSG_ERROR, NLMSG_DONE):
                    status = struct.unpack_from("=i", payload)[0] if len(payload) >= 4 else 0
                    if status:
                        raise OSError(-status, os.strerror(-status))
                    return result
                if dump:
                    result.append(payload)
                else:
                    return [payload]
        raise TimeoutError("Netlink request timed out")

    def events(self):
        for _ in range(64):
            try:
                yield from receive(self.socket, nonblocking=True)
            except BlockingIOError:
                return
        raise OSError(errno.ENOBUFS, "Netlink event backlog exceeded")

    def join(self, group):
        self.socket.setsockopt(SOL_NETLINK, NETLINK_ADD_MEMBERSHIP, struct.pack("=I", group))


# ============================================================
# Link and Wi-Fi observations
# ============================================================

@dataclass(frozen=True)
class Link:
    index: int
    name: str
    kind: str
    identity: str
    physical: bool
    carrier: bool
    counters: tuple[int, int] | None
    radio: str | None = None


@dataclass(frozen=True)
class Association:
    ssid: bytes
    bssid: bytes | None


def link_message(payload):
    _, _, _, index, flags, _ = LINK_HEADER.unpack_from(payload)
    return index, flags, attributes(payload[LINK_HEADER.size:])


def link_snapshot(payloads, boot, sysfs=Path("/sys/class/net")):
    links = {}
    for payload in payloads:
        index, flags, fields = link_message(payload)
        name = os.fsdecode(fields[IFLA_IFNAME].rstrip(b"\0"))
        location = sysfs / name
        device = os.path.realpath(location / "device") if (location / "device").exists() else ""
        radio = os.path.realpath(location / "phy80211") if (location / "phy80211").exists() else None
        kind = attributes(fields.get(IFLA_LINKINFO, b"")).get(IFLA_INFO_KIND, b"").rstrip(b"\0").decode("ascii", "replace")
        stacked = integer(fields.get(IFLA_LINK, b""), 4) not in (None, index)
        physical = bool(device and "/devices/virtual/" not in device and not (kind or stacked or flags & IFF_LOOPBACK))
        permanent = fields.get(IFLA_PERM_ADDRESS, b"")
        if physical and not permanent:
            try:
                if (location / "addr_assign_type").read_text().strip() == "0":
                    permanent = fields.get(IFLA_ADDRESS, b"")
            except OSError:
                pass
        try:
            inode = location.stat().st_ino
        except OSError:
            inode = 0
        identity = f"{device}|{permanent.hex()}" if physical else f"{boot}|{index}|{inode}"
        kind = "wifi" if radio or (location / "wireless").exists() else kind or (
            "loopback" if flags & IFF_LOOPBACK else "ethernet" if physical else "virtual")
        stats = fields.get(IFLA_STATS64, b"")
        counters = struct.unpack_from("=QQ", stats, 16) if len(stats) >= 32 else None
        links[index] = Link(index, name, kind, identity, physical, bool(flags & IFF_UP and flags & IFF_LOWER_UP),
                            counters, radio)
    return links


def ssid_element(elements):
    offset = 0
    while offset + 2 <= len(elements):
        kind, length = elements[offset:offset + 2]
        offset += 2
        if offset + length > len(elements):
            return None
        if kind == 0:
            return valid_ssid(elements[offset:offset + length])
        offset += length
    return None


def valid_ssid(value):
    return value if 0 < len(value) <= 32 and any(value) else None


def associated_bss(payloads):
    found = set()
    for payload in payloads:
        fields = attributes(payload[GENL_HEADER.size:])
        bss = attributes(fields.get(ATTR_BSS, b""))
        if integer(bss.get(BSS_STATUS, b""), 4) != BSS_ASSOCIATED:
            continue
        ssid = ssid_element(bss.get(BSS_INFORMATION_ELEMENTS, b"")) or ssid_element(bss.get(BSS_BEACON_IES, b""))
        if ssid:
            found.add(Association(ssid, bss.get(BSS_BSSID)))
    # Multiple active BSS records with the same SSID can represent Wi-Fi MLO.
    if len({item.ssid for item in found}) == 1:
        return next(iter(found)) if len(found) == 1 else Association(next(iter(found)).ssid, None)
    return None


@dataclass(frozen=True)
class WifiEvent:
    index: int
    kind: str
    bssid: bytes | None
    ssid: bytes | None


def wifi_event(payload):
    command, _, _ = GENL_HEADER.unpack_from(payload)
    fields = attributes(payload[GENL_HEADER.size:])
    index = integer(fields.get(ATTR_IFINDEX, b""), 4)
    if index is None:
        return None
    bssid = fields.get(ATTR_MAC)
    ssid = valid_ssid(fields.get(ATTR_SSID, b""))
    frame = fields.get(ATTR_FRAME, b"")
    if command in (DEAUTHENTICATE, DISASSOCIATE, ASSOCIATE) and len(frame) >= 24:
        bssid = frame[16:22]
    if command in (DISCONNECT, DEAUTHENTICATE, DISASSOCIATE, DEL_INTERFACE):
        return WifiEvent(index, "disconnect", bssid, None)
    if command == CONNECT and integer(fields.get(ATTR_STATUS_CODE, b""), 2) == 0:
        return WifiEvent(index, "connect", bssid, ssid)
    if command == ASSOCIATE and len(frame) >= 30 and frame[26:28] == b"\0\0":
        return WifiEvent(index, "associate", bssid, ssid)
    if command == ROAM:
        return WifiEvent(index, "roam", bssid, ssid)
    if command == NEW_INTERFACE:
        return WifiEvent(index, "change", None, None)
    return None


class Wifi:
    def __init__(self):
        self.query = Netlink(NETLINK_GENERIC)
        self.listener = None
        try:
            body = GENL_HEADER.pack(CTRL_GETFAMILY, 2, 0) + attr(CTRL_FAMILY_NAME, b"nl80211\0")
            reply, = self.query.request(CTRL_ID, body)
            fields = attributes(reply[GENL_HEADER.size:])
            self.family = integer(fields[CTRL_FAMILY_ID], 2)
            groups = [attributes(value) for value in attributes(fields.get(CTRL_GROUPS, b"")).values()]
            self.listener = Netlink(NETLINK_GENERIC, listening=True)
            mlme = next(group for group in groups if group.get(CTRL_GROUP_NAME) == b"mlme\0")
            self.listener.join(integer(mlme[CTRL_GROUP_ID], 4))
            for group in groups:
                if group.get(CTRL_GROUP_NAME) == b"config\0":
                    self.listener.join(integer(group[CTRL_GROUP_ID], 4))
        except (OSError, StopIteration, KeyError, ValueError) as error:
            self.close()
            raise OSError("Could not subscribe to nl80211") from error

    def close(self):
        self.query.close()
        if self.listener:
            self.listener.close()

    def events(self):
        for (family, _, _, _), payload in self.listener.events():
            if family == NLMSG_OVERRUN:
                raise OSError(errno.ENOBUFS, "Lost nl80211 events")
            if family == self.family and (event := wifi_event(payload)):
                yield event

    def interfaces(self):
        payloads = self.query.request(self.family, GENL_HEADER.pack(GET_INTERFACE, 1, 0), dump=True)
        interfaces = {}
        for payload in payloads:
            fields = attributes(payload[GENL_HEADER.size:])
            index = integer(fields.get(ATTR_IFINDEX, b""), 4)
            if index is not None:
                interfaces[index] = fields
        return interfaces

    def association(self, index, fields):
        ssid = valid_ssid(fields.get(ATTR_SSID, b""))
        # Some drivers omit the station SSID from GET_INTERFACE. Read only the already-associated BSS.
        body = GENL_HEADER.pack(GET_SCAN, 1, 0) + attr(ATTR_IFINDEX, struct.pack("=I", index))
        try:
            observed = associated_bss(self.query.request(self.family, body, dump=True))
        except OSError:
            observed = None
        return observed or (Association(ssid, None) if ssid else None)
