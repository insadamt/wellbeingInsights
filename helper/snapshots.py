"""Rebuildable completed-period rollups, streamed one app at a time; depends on indexed aggregates and SQLite."""
import datetime as dt
import json

from activity import SCREEN_TIME
from aggregates import combined, direct, finish, pieces, zero_app
from periods import DAY, periods


def key_for(kind, start, end, first_day):
    return kind, str(start), str(end), first_day if kind == "week" else -1


def ensure_snapshot(db, kind, start, end, today, first_day=1):
    key = key_for(kind, start, end, first_day)
    saved = db.execute("SELECT data,dirty FROM snapshots WHERE kind=? AND start=? AND end=? AND first_day=?", key).fetchone()
    if saved and not saved["dirty"]:
        return key
    base = direct(db, start, end, today, monthly=kind == "year")
    with db:
        db.execute("INSERT INTO snapshots VALUES (?,?,?,?,?,0) ON CONFLICT(kind,start,end,first_day) DO UPDATE SET data=excluded.data,dirty=0", (*key, json.dumps(base)))
        db.execute("DELETE FROM app_snapshots WHERE kind=? AND start=? AND end=? AND first_day=?", key)
        current_id, value = None, None

        def save():
            if current_id is not None:
                db.execute("INSERT INTO app_snapshots VALUES (?,?,?,?,?,?)", (*key, current_id, json.dumps(finish(value))))

        rows = db.execute("SELECT s.identity_id,a.date,SUM(a.seconds) seconds,d.observed FROM daily_apps a JOIN sources s ON s.raw_id=a.raw_id JOIN days d ON d.date=a.date WHERE a.date BETWEEN ? AND ? GROUP BY s.identity_id,a.date ORDER BY s.identity_id,a.date", (str(start), str(end)))
        for row in rows:
            if row["identity_id"] != current_id:
                save()
                current_id, value = row["identity_id"], zero_app(base)
                buckets = {bucket["date"]: bucket for bucket in value["chart"]}
            seconds = row["seconds"]
            value["total"] += seconds
            if row["observed"] and seconds > 0:
                value["active_days"] += 1
                if value["peak"] is None or seconds > value["peak"]["active"]:
                    value["peak"] = {"date": row["date"], "active": seconds}
            buckets[row["date"][:7] if kind == "year" else row["date"]]["seconds"] += seconds
        save()
    return key


def read_snapshot(db, kind, start, end, today, app_id=None, first_day=1):
    key = ensure_snapshot(db, kind, start, end, today, first_day)
    base = json.loads(db.execute("SELECT data FROM snapshots WHERE kind=? AND start=? AND end=? AND first_day=?", key).fetchone()[0])
    if app_id is None:
        return base
    row = db.execute("SELECT data FROM app_snapshots WHERE kind=? AND start=? AND end=? AND first_day=? AND app_id=?", (*key, app_id)).fetchone()
    return json.loads(row[0]) if row else zero_app(base)


def aggregate(db, start, end, today, app_id=None, kind="day", first_day=1, force_direct=False, metric=SCREEN_TIME):
    if start is None:
        return None
    monthly = kind == "year" or kind in ("all", "custom") and (end - start).days + 1 > 92
    if force_direct or metric != SCREEN_TIME:
        return direct(db, start, end, today, app_id, monthly, metric=metric)
    if kind in ("week", "month", "year") and end < today:
        return read_snapshot(db, kind, start, end, today, app_id, first_day)
    if kind in ("year", "all") and monthly:
        values = (direct(db, a, b, today, app_id, True) if part == "direct" else read_snapshot(db, part, a, b, today, app_id, first_day) for part, a, b in pieces(start, end, today))
        return combined(values, start, end, today, True)
    return direct(db, start, end, today, app_id, monthly)


def totals_sql(db, kind, start, end, today, first_day, force_direct=False, metric=SCREEN_TIME):
    if start is None:
        return "SELECT NULL app_id,0 seconds WHERE 0", []
    if metric != SCREEN_TIME:
        return (f"SELECT s.identity_id app_id,SUM(a.{metric}) seconds FROM daily_activity a "
                f"JOIN sources s ON s.raw_id=a.raw_id WHERE a.date BETWEEN ? AND ? AND a.{metric}>0 GROUP BY s.identity_id",
                [str(start), str(min(end, today))])
    segments = list(pieces(start, end, today)) if kind in ("year", "all") and not force_direct else [(kind, start, min(end, today))]
    expressions, args = [], []
    for part, a, b in segments:
        if not force_direct and part in ("week", "month", "year") and b < today:
            key = ensure_snapshot(db, part, a, b, today, first_day)
            expressions.append("SELECT app_id,json_extract(data,'$.total') seconds FROM app_snapshots WHERE kind=? AND start=? AND end=? AND first_day=?")
            args.extend(key)
        else:
            expressions.append("SELECT s.identity_id app_id,SUM(a.seconds) seconds FROM daily_apps a JOIN sources s ON s.raw_id=a.raw_id WHERE a.date BETWEEN ? AND ? GROUP BY s.identity_id")
            args.extend((str(a), str(b)))
    sql = " UNION ALL ".join(expressions) or "SELECT NULL app_id,0 seconds WHERE 0"
    return "SELECT app_id,SUM(seconds) seconds FROM (" + sql + ") GROUP BY app_id", args


def register_date(db, date, today, first_day):
    for kind in ("week", "month", "year"):
        _, a, b, _, _ = periods({"kind": kind, "anchor": str(min(date, today)), "first_day": first_day}, today, None)
        if b < today:
            db.execute("INSERT OR IGNORE INTO snapshots(kind,start,end,first_day) VALUES (?,?,?,?)", key_for(kind, a, b, first_day))


def background_work(db, payload):
    today = dt.date.fromisoformat(payload.get("today", str(dt.date.today())))
    first_day = int(payload.get("first_day", 1))
    cursor = db.execute("SELECT after_date FROM snapshot_cursor WHERE first_day=?", (first_day,)).fetchone()
    after = cursor[0] if cursor else ""
    dates = [row[0] for row in db.execute("SELECT date FROM days WHERE date>? ORDER BY date LIMIT 32", (after,))]
    # Both registration and building have fixed batch sizes, including the first historical backfill.
    with db:
        register_date(db, today - DAY, today, first_day)
        for date in dates:
            register_date(db, dt.date.fromisoformat(date), today, first_day)
        if dates:
            db.execute("INSERT OR REPLACE INTO snapshot_cursor VALUES (?,?)", (first_day, dates[-1]))
    job = db.execute("SELECT kind,start,end,first_day FROM snapshots WHERE dirty=1 ORDER BY end DESC,kind LIMIT 1").fetchone()
    if job:
        ensure_snapshot(db, job["kind"], dt.date.fromisoformat(job["start"]), dt.date.fromisoformat(job["end"]), today, job["first_day"])
    more = db.execute("SELECT 1 FROM snapshots WHERE dirty=1 LIMIT 1").fetchone() is not None
    return {"built": int(job is not None), "more": more or len(dates) == 32}
