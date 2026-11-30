"""Persist and validate daily compositor counters using the shared app catalog and SQLite archive."""

from schema import ensure_source
from store import metadata, parse_date, seconds

SCREEN_TIME = "screen_time"
EVENT_METRICS = ("openings", "switches")


def metric_for(payload):
    metric = payload.get("metric", SCREEN_TIME)
    if metric not in (SCREEN_TIME, *EVENT_METRICS):
        raise ValueError("Invalid activity metric")
    return metric


def activity_rows(activity):
    if not isinstance(activity, list):
        raise ValueError("Expected activity days")
    dates = set()
    for day in activity:
        if not isinstance(day, dict) or not isinstance(day.get("apps"), dict):
            raise ValueError("Invalid activity day")
        date = parse_date(day.get("date")).isoformat()
        if date in dates:
            raise ValueError("Duplicate activity date")
        dates.add(date)
        apps = {}
        for raw_id, counters in day["apps"].items():
            if not isinstance(raw_id, str) or not raw_id.strip() or len(raw_id) > 4096:
                raise ValueError("Invalid activity app ID")
            if not isinstance(counters, dict) or set(counters) != set(EVENT_METRICS):
                raise ValueError("Invalid app counters")
            counts = tuple(seconds(counters[metric]) for metric in EVENT_METRICS)
            if any(counts):
                apps[raw_id] = counts
        yield date, apps


def add_day(db, date, apps, restore=False):
    openings, switches = (seconds(sum(counts[index] for counts in apps.values())) for index in range(2))
    db.execute(
        "INSERT INTO activity_days VALUES (?,?,?) ON CONFLICT(date) DO UPDATE SET "
        "openings=openings+excluded.openings,switches=switches+excluded.switches",
        (date, openings, switches),
    )
    new_sources = False
    for raw_id, counts in apps.items():
        if not db.execute("SELECT 1 FROM sources WHERE raw_id=?", (raw_id,)).fetchone():
            if restore:
                raise ValueError("Activity app missing from backup catalog")
            ensure_source(db, raw_id)
            new_sources = True
        db.execute(
            "INSERT INTO daily_activity VALUES (?,?,?,?) ON CONFLICT(date,raw_id) DO UPDATE SET "
            "openings=openings+excluded.openings,switches=switches+excluded.switches",
            (date, raw_id, *counts),
        )
    totals = db.execute("SELECT openings,switches FROM activity_days WHERE date=?", (date,)).fetchone()
    for total in totals:
        seconds(total)
    return new_sources


def record(db, payload):
    session = payload.get("session")
    sequence = seconds(payload.get("sequence"))
    if not isinstance(session, str) or not session or len(session) > 128 or not sequence:
        raise ValueError("Expected an activity session and batch sequence")
    rows = list(activity_rows(payload.get("activity")))
    changed = []
    new_sources = False
    with db:
        db.execute("BEGIN IMMEDIATE")
        saved = metadata(db)
        floor = saved.get("ingest_floor", "")
        last = db.execute("SELECT sequence FROM activity_receipts WHERE session=?", (session,)).fetchone()
        duplicate = last is not None and last[0] >= sequence
        for date, apps in rows:
            if date < floor:
                continue
            if duplicate:
                # The helper may have committed before its reply was lost.
                changed.append(date)
            elif apps or not db.execute("SELECT 1 FROM activity_days WHERE date=?", (date,)).fetchone():
                new_sources |= add_day(db, date, apps)
                changed.append(date)
        if not duplicate:
            db.execute("INSERT OR REPLACE INTO activity_receipts VALUES (?,?)", (session, sequence))
    return {"changed_dates": changed, "new_sources": new_sources, "duplicate": duplicate}
