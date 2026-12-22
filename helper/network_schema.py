"""Network archive records and backup validation. Runtime leases and counter baselines stay local."""

import datetime as dt
import json
import math
import re


# A sample older than this says nothing about the current connection.
STALE_MS = 15_000
GROUP_ICONS = ("wifi", "home", "work", "school", "public", "travel_explore", "folder")
TABLES = (
    "network_interfaces", "network_names", "network_groups", "network_members",
    "network_sessions", "network_session_days", "network_interface_hours", "network_hours",
)
SCHEMA = (
    """CREATE TABLE IF NOT EXISTS network_interfaces(
       id TEXT PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL,
       physical INTEGER NOT NULL CHECK(physical IN (0,1)))""",
    "CREATE TABLE IF NOT EXISTS network_names(id TEXT PRIMARY KEY, name TEXT NOT NULL)",
    "CREATE TABLE IF NOT EXISTS network_groups(id TEXT PRIMARY KEY, name TEXT NOT NULL, icon TEXT NOT NULL)",
    """CREATE TABLE IF NOT EXISTS network_members(group_id TEXT NOT NULL REFERENCES network_groups ON DELETE CASCADE,
       network_id TEXT PRIMARY KEY REFERENCES network_names)""",
    """CREATE TABLE IF NOT EXISTS network_sessions(
       id TEXT PRIMARY KEY, interface_id TEXT NOT NULL REFERENCES network_interfaces,
       network_id TEXT NOT NULL REFERENCES network_names,
       start_ms INTEGER NOT NULL, last_ms INTEGER NOT NULL CHECK(last_ms>=start_ms),
       start_day TEXT NOT NULL, last_day TEXT NOT NULL, ended INTEGER NOT NULL CHECK(ended IN (0,1)),
       connected_here INTEGER NOT NULL CHECK(connected_here IN (0,1)))""",
    "CREATE INDEX IF NOT EXISTS network_sessions_last ON network_sessions(last_day,start_ms DESC,id DESC)",
    "CREATE INDEX IF NOT EXISTS network_sessions_name ON network_sessions(network_id,start_day,last_day)",
    """CREATE TABLE IF NOT EXISTS network_session_days(
       session_id TEXT NOT NULL REFERENCES network_sessions ON DELETE CASCADE, day TEXT NOT NULL,
       duration_ms INTEGER NOT NULL CHECK(duration_ms>=0),
       rx INTEGER CHECK(rx>=0), tx INTEGER CHECK(tx>=0), CHECK((rx IS NULL)=(tx IS NULL)),
       PRIMARY KEY(session_id,day)) WITHOUT ROWID""",
    "CREATE INDEX IF NOT EXISTS network_session_days_by_day ON network_session_days(day,session_id)",
    """CREATE TABLE IF NOT EXISTS network_interface_hours(
       interface_id TEXT NOT NULL REFERENCES network_interfaces, day TEXT NOT NULL,
       hour INTEGER NOT NULL CHECK(hour BETWEEN 0 AND 23), rx INTEGER NOT NULL CHECK(rx>=0),
       tx INTEGER NOT NULL CHECK(tx>=0), PRIMARY KEY(interface_id,day,hour)) WITHOUT ROWID""",
    "CREATE INDEX IF NOT EXISTS network_interfaces_by_day ON network_interface_hours(day,hour)",
    """CREATE TABLE IF NOT EXISTS network_hours(
       day TEXT NOT NULL, hour INTEGER NOT NULL CHECK(hour BETWEEN 0 AND 23),
       rx INTEGER NOT NULL CHECK(rx>=0), tx INTEGER NOT NULL CHECK(tx>=0),
       observed_ms INTEGER NOT NULL CHECK(observed_ms>0),
       peak_rx REAL NOT NULL CHECK(peak_rx>=0), peak_tx REAL NOT NULL CHECK(peak_tx>=0),
       PRIMARY KEY(day,hour)) WITHOUT ROWID""",
    """CREATE TABLE IF NOT EXISTS network_runtime(
       singleton INTEGER PRIMARY KEY CHECK(singleton=1), lease TEXT NOT NULL,
       sampled_ms INTEGER NOT NULL, state TEXT NOT NULL, live TEXT NOT NULL)""",
)


def safe_label(value, limit):
    return isinstance(value, str) and bool(value) and len(value) <= limit and all(char.isprintable() for char in value)


def ssid_label(value):
    # Keep the exact SSID bytes as the identity even when the label needs escaping.
    return "".join(char if char.isprintable() else f"\\u{ord(char):04x}"
                   for char in value.decode("utf-8", errors="backslashreplace"))


def write_backup(db, stream):
    stream.write("{")
    for table_index, table in enumerate(TABLES):
        stream.write(("," if table_index else "") + json.dumps(table) + ":[")
        for row_index, row in enumerate(db.execute(f"SELECT * FROM {table} ORDER BY 1")):
            values = list(row)
            if table == "network_sessions":
                values[7] = 1
            stream.write(("," if row_index else "") + json.dumps(values, ensure_ascii=False))
        stream.write("]")
    stream.write("}")


def valid_id(value, length):
    return isinstance(value, str) and bool(re.fullmatch(f"[0-9a-f]{{{length}}}", value))


def bounded_integer(value, lower=0, upper=2**63 - 1):
    return type(value) is int and lower <= value <= upper


def valid_day(value):
    return isinstance(value, str) and len(value) == 10 and dt.date.fromisoformat(value).isoformat() == value


def valid_rate(value):
    return type(value) in (int, float) and 0 <= value <= 2**63 - 1 and math.isfinite(value)


def validate_row(table, row):
    if table == "network_interfaces":
        ident, name, kind, physical = row
        return valid_id(ident, 64) and safe_label(name, 128) and safe_label(kind, 64) and bounded_integer(physical, 0, 1)
    if table == "network_names":
        ident, name = row
        return (isinstance(ident, str) and bool(re.fullmatch(r"(?:[0-9a-f]{2}){1,32}", ident))
                and any(raw := bytes.fromhex(ident)) and name == ssid_label(raw))
    if table == "network_groups":
        ident, name, icon = row
        return valid_id(ident, 32) and safe_label(name, 80) and icon in GROUP_ICONS
    if table == "network_members":
        return all(isinstance(value, str) for value in row)
    if table == "network_sessions":
        _, _, _, start, end, start_day, end_day, ended, connected = row
        return (valid_id(row[0], 32) and bounded_integer(start, 0, 253402300799999)
                and bounded_integer(end, start, 253402300799999) and valid_day(start_day)
                and valid_day(end_day) and type(ended) is int and ended == 1 and bounded_integer(connected, 0, 1))
    if table == "network_session_days":
        _, day, duration, rx, tx = row
        return (valid_day(day) and bounded_integer(duration, 0, 90_000_000)
                and ((rx is None and tx is None) or (bounded_integer(rx) and bounded_integer(tx))))
    if table == "network_interface_hours":
        _, day, hour, rx, tx = row
        return valid_day(day) and bounded_integer(hour, 0, 23) and bounded_integer(rx) and bounded_integer(tx)
    day, hour, rx, tx, duration, peak_rx, peak_tx = row
    return (valid_day(day) and bounded_integer(hour, 0, 23) and bounded_integer(rx) and bounded_integer(tx)
            and bounded_integer(duration, 1, 90_000_000) and valid_rate(peak_rx) and valid_rate(peak_tx))


def restore_backup(db, data):
    if not isinstance(data, dict) or set(data) != set(TABLES):
        raise ValueError("Invalid Network backup")
    for table in TABLES:
        rows = data[table]
        count = len(db.execute(f"PRAGMA table_info({table})").fetchall())
        if not isinstance(rows, list) or any(not isinstance(row, list) or len(row) != count
                                             or not validate_row(table, row) for row in rows):
            raise ValueError("Invalid Network backup rows")
        fields = ",".join("?" for _ in range(count))
        db.executemany(f"INSERT INTO {table} VALUES({fields})", rows)
    if db.execute("""SELECT 1 FROM network_session_days d JOIN network_sessions s ON s.id=d.session_id
                     WHERE d.day<MIN(s.start_day,s.last_day) OR d.day>MAX(s.start_day,s.last_day) LIMIT 1""").fetchone():
        raise ValueError("Invalid Network session dates")
