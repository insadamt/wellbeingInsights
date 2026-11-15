"""Permanent usage archive and reset-aware ingestion; depends only on SQLite/std lib."""

import datetime as dt
import json
import os
from pathlib import Path
import sqlite3

SCHEMA_VERSION = 1
MAX_SECONDS = 2**53 - 1


def parse_date(value):
    if not isinstance(value, str) or len(value) != 10:
        raise ValueError("Expected an ISO date: YYYY-MM-DD")
    result = dt.date.fromisoformat(value)
    if result.isoformat() != value:
        raise ValueError("Expected an ISO date: YYYY-MM-DD")
    return result


def seconds(value):
    if type(value) is not int or not 0 <= value <= MAX_SECONDS:
        raise ValueError("Usage seconds must be a nonnegative safe integer")
    return value


def validate_day(day):
    if not isinstance(day, dict):
        raise ValueError("Invalid day")
    date = parse_date(day.get("date")).isoformat()
    active = seconds(day.get("active"))
    apps = day.get("apps")
    if not isinstance(apps, dict) or any(
        not isinstance(key, str) or not key or len(key) > 4096 for key in apps
    ):
        raise ValueError("Invalid app IDs")
    apps = {key: seconds(value) for key, value in apps.items()}
    if sum(apps.values()) > active:
        raise ValueError("App usage exceeds active screen time")
    return {"date": date, "active": active, "apps": apps}


def archive_path():
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    return state / "dms/plugins/wellbeingInsights/archive.sqlite3"


def connect(path):
    path = Path(path)
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    db = sqlite3.connect(path, timeout=5)
    db.row_factory = sqlite3.Row
    os.chmod(path, 0o600)
    version = db.execute("PRAGMA user_version").fetchone()[0]
    if version not in (0, SCHEMA_VERSION):
        db.close()
        raise ValueError("Unsupported archive schema version")
    if version == 0:
        with db:
            db.execute("CREATE TABLE IF NOT EXISTS days (date TEXT PRIMARY KEY, "
                       "active INTEGER NOT NULL, apps TEXT NOT NULL, "
                       "source_active INTEGER NOT NULL, source_apps TEXT NOT NULL, "
                       "offset_active INTEGER NOT NULL, offset_apps TEXT NOT NULL, "
                       "observed INTEGER NOT NULL)")
            db.execute("CREATE TABLE IF NOT EXISTS metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
            db.execute(f"PRAGMA user_version = {SCHEMA_VERSION}")
    return db


def metadata(db):
    return dict(db.execute("SELECT key, value FROM metadata"))


def set_metadata(db, key, value):
    db.execute("INSERT OR REPLACE INTO metadata VALUES (?, ?)", (key, str(value)))


def ingest(db, payload):
    today = parse_date(payload["today"]).isoformat()
    days = payload.get("days")
    if not isinstance(days, list) or len(days) > 92:
        raise ValueError("Expected at most 92 source days")
    validated = [validate_day(day) for day in days]
    if len({day["date"] for day in validated}) != len(validated):
        raise ValueError("Duplicate source dates")
    if any(day["date"] > today for day in validated):
        raise ValueError("Source dates cannot be in the future")
    with db:
        # An explicit archive clear must not immediately reimport old DMS history.
        floor = metadata(db).get("ingest_floor", "")
        for day in validated:
            date, active, apps = day["date"], day["active"], day["apps"]
            if date < floor:
                continue
            previous = db.execute("SELECT * FROM days WHERE date = ?", (date,)).fetchone()
            observed = int(date == today or active > 0)
            if previous:
                offset = previous["offset_active"]
                offsets = json.loads(previous["offset_apps"])
                if active < previous["source_active"]:
                    offset += previous["source_active"]
                    for app, value in json.loads(previous["source_apps"]).items():
                        offsets[app] = offsets.get(app, 0) + value
                observed = max(observed, previous["observed"])
            else:
                offset, offsets = 0, {}
            totals = dict(offsets)
            for app, value in apps.items():
                totals[app] = totals.get(app, 0) + value
            values = (date, seconds(offset + active), json.dumps(totals), active,
                      json.dumps(apps), offset, json.dumps(offsets), observed)
            db.execute("INSERT OR REPLACE INTO days VALUES (?, ?, ?, ?, ?, ?, ?, ?)", values)
        set_metadata(db, "last_sync", dt.datetime.now(dt.timezone.utc).isoformat())
    return {"last_sync": metadata(db).get("last_sync"), "imported": len(validated)}


def read_days(db, start, end):
    rows = db.execute("SELECT date, active, apps, observed FROM days "
                      "WHERE date BETWEEN ? AND ? ORDER BY date", (start, end))
    return [{**dict(row), "apps": json.loads(row["apps"])} for row in rows]
