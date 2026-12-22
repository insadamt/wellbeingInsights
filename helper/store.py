"""Permanent usage archive and reset-aware ingestion; depends only on SQLite/std lib."""

import datetime as dt
import json
import os
from pathlib import Path
import sqlite3
from schema import SCHEMA_VERSION, ensure_source, upgrade

MAX_SECONDS = 2**53 - 1
# Set by a restore until DMS has reported once: until then it is not known whose daily totals the archive holds.
RESTORED = "restored_days"
# Seconds DMS may have reported before saving them. It saves every minute and drops a gap of more than two.
UNSAVED = 120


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
    db.execute("PRAGMA foreign_keys = ON")
    # An upper limit, taken only as far as a report reads: a year of AI records does not fit in SQLite's usual 2 MB.
    db.execute("PRAGMA cache_size = -65536")
    try:
        upgrade(db, path)
    except Exception:
        db.close()
        raise
    return db


def metadata(db):
    return dict(db.execute("SELECT key, value FROM metadata"))


def set_metadata(db, key, value):
    db.execute("INSERT OR REPLACE INTO metadata VALUES (?, ?)", (key, str(value)))


def first_day(db, agents=True):
    """The first day any source recorded; days DMS only lists as empty do not count, nor AI use without `agents`."""
    return db.execute("""SELECT MIN(first) FROM (SELECT MIN(date) first FROM days WHERE observed=1
        UNION ALL SELECT MIN(date) FROM activity_days UNION ALL SELECT MIN(date) FROM keyboard_hours
        UNION ALL SELECT MIN(date) FROM pointing_hours UNION ALL SELECT MIN(date) FROM screen_hours
        UNION ALL SELECT MIN(day) FROM network_hours UNION ALL SELECT MIN(day) FROM ai_records WHERE ?)""", (agents,)).fetchone()[0]


def day_counters(db, date):
    row = db.execute("SELECT source_active, source_apps, offset_active, offset_apps FROM days WHERE date=?", (date,)).fetchone()
    if not row:
        return {"active": 0, "apps": {}, "offset": 0, "offset_apps": {}}
    return {"active": row["source_active"], "apps": json.loads(row["source_apps"]),
            "offset": row["offset_active"], "offset_apps": json.loads(row["offset_apps"])}


def continues(active, apps, day):
    """Whether a lower reading is the same count, short of what DMS had not saved when it stopped, and not a new one."""
    return active - day["active"] <= UNSAVED and all(value - day["apps"].get(app, 0) <= UNSAVED for app, value in apps.items())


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
    # A same-day DMS reset can occur inside the write interval. Replay the
    # observed pre-reset peak and reset before storing the latest row.
    checkpoints = payload.get("checkpoints", [])
    if not isinstance(checkpoints, list):
        raise ValueError("Expected checkpoint list")
    replay = {day["date"]: [] for day in validated}
    for raw in checkpoints:
        day = validate_day(raw)
        if day["date"] not in replay:
            raise ValueError("Checkpoints require a matching final sample")
        replay[day["date"]].append(day)
    ordered = [item for day in validated for item in (*replay[day["date"]], day)]
    changed, new_sources = [], False
    batch_id = payload.get("checkpoint_batch")
    with db:
        saved = metadata(db)
        if batch_id and saved.get("checkpoint_batch") == batch_id:
            # An interrupted helper may already have committed the checkpoints.
            return {"last_sync": saved.get("last_sync"), "imported": len(validated),
                    "changed_dates": [str(day["date"]) for day in validated],
                    "new_sources": False, "counters": day_counters(db, today)}
        if RESTORED in saved:
            from computers import settle
            db.execute("BEGIN IMMEDIATE")
            settle(db, validated)
        elif len(validated) > 1 and db.execute("SELECT 1 FROM days WHERE offset_active>0").fetchone():
            from computers import drop_recounts
            db.execute("BEGIN IMMEDIATE")
            drop_recounts(db, validated)
        # An explicit archive clear must not immediately reimport old DMS history.
        floor = saved.get("ingest_floor", "")
        for day in ordered:
            date, active, apps = day["date"], day["active"], day["apps"]
            if date < floor:
                continue
            previous = db.execute("SELECT * FROM days WHERE date = ?", (date,)).fetchone()
            observed = int(date == today or active > 0)
            if previous:
                offset = previous["offset_active"]
                offsets = json.loads(previous["offset_apps"])
                if active < previous["source_active"]:
                    counted = json.loads(previous["source_apps"])
                    if continues(previous["source_active"], counted, day):
                        # The higher reading stands until the count has caught up with it.
                        active, apps = previous["source_active"], counted
                    else:
                        offset += previous["source_active"]
                        for app, value in counted.items():
                            offsets[app] = offsets.get(app, 0) + value
                observed = max(observed, previous["observed"])
            else:
                offset, offsets = 0, {}
            totals = dict(offsets)
            for app, value in apps.items():
                totals[app] = totals.get(app, 0) + value
            values = (date, seconds(offset + active), json.dumps(totals), active,
                      json.dumps(apps), offset, json.dumps(offsets), observed)
            different = not previous or previous["active"] != values[1] or json.loads(previous["apps"]) != totals or previous["observed"] != observed
            bookkeeping_changed = not previous or previous["source_active"] != active or previous["offset_active"] != offset or json.loads(previous["source_apps"]) != apps or json.loads(previous["offset_apps"]) != offsets
            if different or bookkeeping_changed:
                db.execute("INSERT INTO days VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(date) DO UPDATE SET active=excluded.active,apps=excluded.apps,source_active=excluded.source_active,source_apps=excluded.source_apps,offset_active=excluded.offset_active,offset_apps=excluded.offset_apps,observed=excluded.observed", values)
            if different:
                if date not in changed:
                    changed.append(date)
                db.execute("DELETE FROM daily_apps WHERE date=?", (date,))
                for raw_id, value in totals.items():
                    new_sources = new_sources or not db.execute("SELECT 1 FROM sources WHERE raw_id=?", (raw_id,)).fetchone()
                    ensure_source(db, raw_id)
                    db.execute("INSERT INTO daily_apps VALUES (?,?,?)", (date, raw_id, value))
                db.execute("UPDATE snapshots SET dirty=1 WHERE start<=? AND end>=?", (date, date))
                from snapshots import register_date
                register_date(db, parse_date(date), parse_date(today), payload.get("first_day", 1))
        running = db.execute("SELECT active FROM days WHERE date=?", (today,)).fetchone()
        if running and today in replay:
            from running_total import current_minute, note
            note(db, today, current_minute(payload, parse_date(today)), running[0])
        set_metadata(db, "last_sync", dt.datetime.now(dt.timezone.utc).isoformat())
        if batch_id:
            set_metadata(db, "checkpoint_batch", batch_id)
    result = {"last_sync": metadata(db).get("last_sync"), "imported": len(validated),
              "changed_dates": changed, "new_sources": bool(new_sources)}
    if payload.get("live_counters"):
        result["counters"] = day_counters(db, today)
    return result


def read_days(db, start, end):
    rows = db.execute("SELECT date, active, apps, observed FROM days "
                      "WHERE date BETWEEN ? AND ? ORDER BY date", (start, end))
    return [{**dict(row), "apps": json.loads(row["apps"])} for row in rows]
