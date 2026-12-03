"""Persist aggregate screen metrics and reconcile compositor identities in the device catalog."""

import datetime as dt
import json

from device_store import integer, name, opaque
from pointing_metrics import number
from screen_activity import COUNTERS, DURATIONS, GRID_METRICS, METRICS
from screen_geometry import COLUMNS, ROWS
from store_dates import hour_key

BACKUP_TABLES = ("screen_sources", "screen_hours", "screen_grid")
HOUR_FIELDS = ",".join(f"{field} REAL NOT NULL CHECK({field}>=0)" for field in METRICS)
GRID_FIELDS = ",".join(f"{field} REAL NOT NULL CHECK({field}>=0)" for field in GRID_METRICS)
SCHEMA = (
    """CREATE TABLE screen_sources(id TEXT PRIMARY KEY REFERENCES device_hardware(id) ON DELETE CASCADE,
        metadata TEXT NOT NULL) WITHOUT ROWID""",
    f"""CREATE TABLE screen_hours(source TEXT REFERENCES screen_sources(id) ON DELETE CASCADE,
        date TEXT, hour INTEGER, utc_offset INTEGER, {HOUR_FIELDS},
        PRIMARY KEY(source,date,hour,utc_offset)) WITHOUT ROWID""",
    f"""CREATE TABLE screen_grid(source TEXT REFERENCES screen_sources(id) ON DELETE CASCADE,
        date TEXT, cell INTEGER, {GRID_FIELDS}, PRIMARY KEY(source,date,cell)) WITHOUT ROWID""",
    "CREATE INDEX screen_hours_date ON screen_hours(date,source,hour)",
    "CREATE INDEX screen_grid_date ON screen_grid(date,source)",
    """CREATE TABLE screen_receipt(slot INTEGER PRIMARY KEY CHECK(slot=1), session TEXT NOT NULL,
        sequence INTEGER NOT NULL, available INTEGER NOT NULL)""",
)


def validate_metadata(data):
    fields = ("width", "height", "mm_width", "mm_height", "scale", "refresh")
    result = {field: number(data[field], 100_000) for field in fields}
    result["id"] = opaque(data["id"])
    result["name"] = name(data["name"], device_name="display")
    result["connector"] = name(data["connector"], optional=True, device_name="display connector")
    result["transform"] = integer(data["transform"], 0, 7)
    for key in ("on", "mirror", "geometry_observed"):
        if type(data[key]) is not bool:
            raise ValueError("Invalid display state")
        result[key] = data[key]
    return result


def validate_hour(row):
    source, date, hour, offset, *metrics = row
    if len(metrics) != len(METRICS):
        raise ValueError("Invalid screen hour")
    stamp = hour_key({"date": date, "hour": hour, "utc_offset": offset})
    return (opaque(source), *stamp, *(number(value, 3_600_000) for value in metrics[:len(DURATIONS)]),
            *(number(value) for value in metrics[-len(COUNTERS):]))


def validate_cell(row):
    source, date, cell, click, movement, presence = row
    return (opaque(source), dt.date.fromisoformat(date).isoformat(), integer(cell, 0, COLUMNS * ROWS - 1),
            number(click), number(movement), number(presence))


def add_totals(db, request):
    for table, identifiers, values, rows in (
        ("screen_hours", ("source", "date", "hour", "utc_offset"), METRICS, map(validate_hour, request["hours"])),
        ("screen_grid", ("source", "date", "cell"), GRID_METRICS, map(validate_cell, request["grid"])),
    ):
        keys = ",".join(identifiers)
        insert = ",".join("?" for _ in (*identifiers, *values))
        updates = ",".join(f"{key}={key}+excluded.{key}" for key in values)
        db.executemany(f"INSERT INTO {table} VALUES({insert}) ON CONFLICT({keys}) DO UPDATE SET {updates}", rows)


def record(db, request):
    session = opaque(request["session"])
    sequence = integer(request["sequence"], 1, 2**53 - 1)
    available = request["available"]
    if type(available) is not bool:
        raise ValueError("Invalid screen observer")
    now = dt.datetime.fromtimestamp(request["observed_at"], dt.timezone.utc).isoformat()
    with db:
        db.execute("BEGIN IMMEDIATE")
        previous = db.execute("SELECT session,sequence,available FROM screen_receipt WHERE slot=1").fetchone()
        last = previous["sequence"] if previous and previous["session"] == session else 0
        if sequence <= last:
            return {"duplicate": True}
        if sequence != last + 1:
            raise ValueError("Missing screen batch")
        present = set(map(opaque, request["present"])) if available else set()
        previously_present = {row[0] for row in db.execute("SELECT id FROM device_hardware WHERE kind='screen' AND present=1")}
        inventory_changed = not last or bool(previous["available"]) != available or present != previously_present
        observed = set()
        for raw in request["devices"]:
            device = validate_metadata(raw)
            identifier = device["id"]
            if identifier in observed:
                raise ValueError("Duplicate display identity")
            observed.add(identifier)
            connected = identifier in present
            db.execute("""INSERT INTO device_hardware(id,name,kind,transport,present,last_seen)
                VALUES(?,?,'screen','unknown',?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,
                present=excluded.present,last_seen=COALESCE(excluded.last_seen,last_seen)""",
                (identifier, device["name"], int(connected), now if connected else None))
            saved = db.execute("""INSERT INTO screen_sources VALUES(?,?) ON CONFLICT(id) DO UPDATE SET metadata=excluded.metadata
                WHERE metadata<>excluded.metadata""", (identifier, json.dumps(device, ensure_ascii=False)))
            inventory_changed |= bool(saved.rowcount)
        if present - observed:
            raise ValueError("Incomplete display inventory")
        db.executemany("UPDATE device_hardware SET present=0 WHERE id=?", ((stale,) for stale in previously_present - present))
        add_totals(db, request)
        db.execute("INSERT OR REPLACE INTO screen_receipt VALUES(1,?,?,?)", (session, sequence, int(available)))
    return {"changed": True, "inventory_changed": inventory_changed}
