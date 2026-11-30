"""Indexed daily aggregation and disjoint-period composition; depends on normalized daily counters, never app JSON scans."""
import calendar
import datetime as dt

from activity import SCREEN_TIME
from periods import DAY, month_start


def bucket_keys(start, end, today, monthly):
    cursor = start.replace(day=1) if monthly else start
    while cursor <= min(end, today):
        yield cursor.isoformat()[:7] if monthly else cursor.isoformat()
        cursor = month_start(cursor, 1) if monthly else cursor + DAY


def finish(value):
    value["average"] = value["total"] / value["calendar_days"]
    value["share"] = value["total"] / value["screen_total"] * 100 if value["screen_total"] else 0
    value["available"] = value["observed_days"] == value["calendar_days"]
    return value


def zero_app(base):
    return finish({**base, "total": 0, "peak": None, "active_days": 0,
                   "chart": [{**bucket, "seconds": 0} for bucket in base["chart"]]})


def direct(db, start, end, today, app_id=None, monthly=False, source_id=None, metric=SCREEN_TIME):
    chart = {key: {"date": key, "seconds": 0, "observed_days": 0} for key in bucket_keys(start, end, today, monthly)}
    value = {"start": str(start), "end": str(end), "total": 0, "screen_total": 0,
             "calendar_days": max(1, (min(end, today) - start).days + 1), "observed_days": 0,
             "peak": None, "active_days": 0}
    event = metric != SCREEN_TIME
    daily, apps = ("activity_days", "daily_activity") if event else ("days", "daily_apps")
    total = metric if event else "active"
    counter = metric if event else "seconds"
    observed = "1" if event else "d.observed"
    selected = f"d.{total}"
    join, args = "", []
    if app_id is not None:
        selected = "COALESCE(a.seconds,0)"
        join = f"LEFT JOIN (SELECT a.date,SUM(a.{counter}) seconds FROM {apps} a JOIN sources s ON s.raw_id=a.raw_id WHERE s.identity_id=? AND a.date BETWEEN ? AND ? GROUP BY a.date) a ON a.date=d.date"
        args = [app_id, str(start), str(min(end, today))]
        if source_id is not None:
            join = join.replace("s.identity_id=? AND", "s.identity_id=? AND a.raw_id=? AND")
            args.insert(1, source_id)
    rows = db.execute(f"SELECT d.date,d.{total} AS active,{observed} AS observed,{selected} seconds FROM {daily} d {join} WHERE d.date BETWEEN ? AND ? ORDER BY d.date", [*args, str(start), str(min(end, today))])
    for row in rows:
        seconds = row["seconds"]
        value["total"] += seconds
        value["screen_total"] += row["active"]
        value["observed_days"] += row["observed"]
        if row["observed"]:
            value["active_days"] += int(seconds > 0)
            if (app_id is None or seconds > 0) and (value["peak"] is None or seconds > value["peak"]["active"]):
                value["peak"] = {"date": row["date"], "active": seconds}
        key = row["date"][:7] if monthly else row["date"]
        chart[key]["seconds"] += seconds
        chart[key]["observed_days"] += row["observed"]
    value["chart"] = list(chart.values())
    value = finish(value)
    if event:
        # Missing observation days cannot contribute known zeros to the daily average.
        value["average"] = value["total"] / max(1, value["observed_days"])
    return value


def pieces(start, end, today):
    cursor, last = start, min(end, today)
    while cursor <= last:
        year_end = dt.date(cursor.year, 12, 31)
        month_end = cursor.replace(day=calendar.monthrange(cursor.year, cursor.month)[1])
        if cursor.month == 1 and cursor.day == 1 and year_end < today and year_end <= last:
            yield "year", cursor, year_end
            cursor = year_end + DAY
        elif cursor.day == 1 and month_end < today and month_end <= last:
            yield "month", cursor, month_end
            cursor = month_end + DAY
        else:
            stop = min(month_end, last)
            yield "direct", cursor, stop
            cursor = stop + DAY


def combined(values, start, end, today, monthly):
    chart = {key: {"date": key, "seconds": 0, "observed_days": 0} for key in bucket_keys(start, end, today, monthly)}
    result = {"start": str(start), "end": str(end), "total": 0, "screen_total": 0,
              "calendar_days": max(1, (min(end, today) - start).days + 1),
              "observed_days": 0, "active_days": 0, "peak": None}
    for value in values:
        for key in ("total", "screen_total", "observed_days", "active_days"):
            result[key] += value[key]
        peak = value["peak"]
        if peak and (result["peak"] is None or peak["active"] > result["peak"]["active"]):
            result["peak"] = peak
        for bucket in value["chart"]:
            key = bucket["date"][:7] if monthly else bucket["date"]
            chart[key]["seconds"] += bucket["seconds"]
            chart[key]["observed_days"] += bucket["observed_days"]
    result["chart"] = list(chart.values())
    return finish(result)
