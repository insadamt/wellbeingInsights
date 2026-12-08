"""Commit Network observations and sessions atomically from Linux link and Wi-Fi snapshots."""

from dataclasses import dataclass
import hashlib
import json
import time
import uuid

from network_linux import Association, Link
from network_schema import ssid_label

SAMPLE_SECONDS = 5
STALE_MS = 15_000


@dataclass(frozen=True)
class Stamp:
    wall: int
    steady: int
    awake_offset: int
    day: str
    hour: int
    utc_offset: int

    @classmethod
    def now(cls):
        wall = time.time_ns() // 1_000_000
        local = time.localtime(wall / 1000)
        steady = time.monotonic_ns() // 1_000_000
        boot = time.clock_gettime_ns(time.CLOCK_BOOTTIME) // 1_000_000
        return cls(wall, steady, boot - steady, time.strftime("%Y-%m-%d", local), local.tm_hour, local.tm_gmtoff)

    def elapsed_from(self, previous):
        elapsed = self.steady - previous.steady
        if (0 <= elapsed <= STALE_MS and self.wall >= previous.wall
                and abs(self.wall - previous.wall - elapsed) < 1000
                and abs(self.awake_offset - previous.awake_offset) < 500
                and self.utc_offset == previous.utc_offset):
            return elapsed
        return None


@dataclass(frozen=True)
class InterfaceSample:
    link: Link
    association: Association | None = None
    broke: bool = False
    # A connect signal proves a start only for the association that the kernel confirms.
    connected: bool = False
    replaced: bool = False


@dataclass(frozen=True)
class Previous:
    interface_id: str
    counters: tuple[int, int] | None
    ssid: bytes | None
    session: str | None


def interface_id(link):
    key = f"{int(link.physical)}|{link.identity}"
    return hashlib.sha256(key.encode(errors="surrogateescape")).hexdigest()


def counter_delta(before, after):
    if before is None or after is None:
        return None
    rx, tx = (b - a for a, b in zip(before, after))
    if min(rx, tx) < 0 or max(rx, tx) > 2**53 - 1:
        return None
    return rx, tx


class Recorder:
    def __init__(self, db):
        self.db = db
        self.lease = uuid.uuid4().hex
        self.previous = {}
        self.stamp = None
        self.state = None

    def close_sessions(self):
        self.db.execute("UPDATE network_sessions SET ended=1 WHERE ended=0")

    def close(self):
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            if self.db.execute("DELETE FROM network_runtime WHERE lease=?", (self.lease,)).rowcount:
                self.close_sessions()

    def sample(self, stamp, current, state="ready", gap=False):
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            lease = self.db.execute("SELECT lease FROM network_runtime WHERE singleton=1").fetchone()
            same_lease = lease is not None and lease[0] == self.lease
            elapsed = stamp.elapsed_from(self.stamp) if self.stamp and same_lease and not gap else None
            previous = self.previous if elapsed is not None else {}
            if elapsed is None:
                self.close_sessions()
            observations, live, aggregate = self.observe(stamp, current, previous, elapsed, state)
            self.db.execute("INSERT OR REPLACE INTO network_runtime VALUES(1,?,?,?,?)", (
                self.lease, stamp.wall, state, json.dumps({"interfaces": live, "speed": aggregate})))
        self.previous, self.stamp, self.state = observations, stamp, state

    def observe(self, stamp, current, previous, elapsed, state):
        observations, live, physical = {}, {}, []
        same_day = bool(elapsed and self.stamp.day == stamp.day)
        for index, sample in sorted(current.items()):
            link = sample.link
            old = previous.get(index)
            if old and sample.replaced:
                self.end_session(old.session)
                old = None
            identifier = interface_id(link)
            if old and old.interface_id != identifier:
                self.end_session(old.session)
                old = None

            name = ssid_label(link.name.encode(errors="surrogateescape"))
            self.db.execute("""INSERT INTO network_interfaces VALUES(?,?,?,?)
                            ON CONFLICT(id) DO UPDATE SET name=excluded.name,kind=excluded.kind
                            WHERE name!=excluded.name OR kind!=excluded.kind""",
                            (identifier, name, link.kind, int(link.physical)))
            delta = counter_delta(old.counters, link.counters) if old and same_day else None
            if delta:
                self.db.execute("""INSERT INTO network_interface_hours VALUES(?,?,?,?,?)
                                ON CONFLICT(interface_id,day,hour) DO UPDATE SET
                                rx=rx+excluded.rx,tx=tx+excluded.tx""",
                                (identifier, stamp.day, stamp.hour, *delta))
                if link.physical:
                    physical.append(delta)
            ssid = sample.association.ssid if sample.association else None
            # Some drivers don't send a usable connect event. Count a transition
            # between consecutive reliable observations of the same interface.
            # Never infer a new start after a restart/gap or from a same-SSID roam.
            observed_start = (ssid and old and old.ssid != ssid and link.carrier
                              and state == self.state == "ready")
            session = self.observe_session(stamp, identifier, old, ssid, sample, delta, elapsed,
                                           sample.connected or bool(observed_start))
            observations[index] = Previous(identifier, link.counters, ssid, session)
            live[identifier] = {"carrier": link.carrier, "network_id": ssid.hex() if ssid else "",
                                "rate": [value * 1000 / elapsed for value in delta] if delta else None}
        for index in previous.keys() - current.keys():
            self.end_session(previous[index].session)
        return observations, live, self.record_global(stamp, physical, elapsed)

    def end_session(self, session):
        if session:
            self.db.execute("UPDATE network_sessions SET ended=1 WHERE id=?", (session,))

    def observe_session(self, stamp, interface, old, ssid, sample, delta, elapsed, connected):
        if old and old.session and not sample.broke and old.ssid == ssid:
            self.db.execute("UPDATE network_sessions SET last_ms=?,last_day=? WHERE id=?",
                            (stamp.wall, stamp.day, old.session))
            if self.stamp.day != stamp.day and elapsed:
                after_midnight = min(elapsed, (stamp.wall + stamp.utc_offset * 1000) % 86_400_000)
                self.add_session_day(self.stamp.day, old.session, elapsed - after_midnight, None)
                self.add_session_day(stamp.day, old.session, after_midnight, None)
            elif elapsed:
                self.add_session_day(stamp.day, old.session, elapsed, delta)
            return old.session
        if old:
            self.end_session(old.session)
        if not ssid:
            return None
        session = uuid.uuid4().hex
        self.db.execute("INSERT OR IGNORE INTO network_names VALUES(?,?)", (ssid.hex(), ssid_label(ssid)))
        self.db.execute("INSERT INTO network_sessions VALUES(?,?,?,?,?,?,?,?,?)", (
            session, interface, ssid.hex(), stamp.wall, stamp.wall, stamp.day, stamp.day, 0, int(connected)))
        return session

    def add_session_day(self, day, session, duration, delta):
        rx, tx = delta or (None, None)
        self.db.execute("""INSERT INTO network_session_days VALUES(?,?,?,?,?)
                        ON CONFLICT(session_id,day) DO UPDATE SET duration_ms=duration_ms+excluded.duration_ms,
                        rx=CASE WHEN excluded.rx IS NULL THEN rx ELSE COALESCE(rx,0)+excluded.rx END,
                        tx=CASE WHEN excluded.tx IS NULL THEN tx ELSE COALESCE(tx,0)+excluded.tx END""",
                        (session, day, duration, rx, tx))

    def record_global(self, stamp, physical, elapsed):
        if not physical:
            return None
        rx, tx = (sum(values) for values in zip(*physical))
        peaks = [value * 1000 / elapsed for value in (rx, tx)]
        self.db.execute("""INSERT INTO network_hours VALUES(?,?,?,?,?,?,?)
                        ON CONFLICT(day,hour) DO UPDATE SET rx=rx+excluded.rx,tx=tx+excluded.tx,
                        observed_ms=observed_ms+excluded.observed_ms,
                        peak_rx=MAX(peak_rx,excluded.peak_rx),peak_tx=MAX(peak_tx,excluded.peak_tx)""",
                        (stamp.day, stamp.hour, rx, tx, elapsed, *peaks))
        return peaks
