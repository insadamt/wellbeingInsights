"""Calendar ranges and automatic full-period deltas; depends on the archive store."""

import calendar
import datetime as dt

from store import metadata, parse_date, read_days

DAY = dt.timedelta(days=1)


def month_start(date, offset=0):
    index = date.year * 12 + date.month - 1 + offset
    year, month = divmod(index, 12)
    return dt.date(year, month + 1, 1)


def periods(selection, today, earliest):
    kind = selection.get("kind", "day")
    anchor = parse_date(selection.get("anchor", today.isoformat())) if kind in ("day", "week", "month", "year") else today
    if anchor > today:
        raise ValueError("Select a date no later than today")
    if kind == "day":
        start, end = anchor, anchor
        prior_start, prior_end = anchor - DAY, anchor - DAY
    elif kind == "week":
        first = selection.get("first_day", 1)
        if type(first) is not int or not 0 <= first <= 6:
            raise ValueError("first_day must use Sunday=0 through Saturday=6")
        start = anchor - DAY * ((anchor.weekday() + 1 - first) % 7)
        end = start + DAY * 6
        prior_start, prior_end = start - DAY * 7, start - DAY
    elif kind == "month":
        start = anchor.replace(day=1)
        end = start.replace(day=calendar.monthrange(start.year, start.month)[1])
        prior_start, prior_end = month_start(start, -1), start - DAY
    elif kind == "year":
        start, end = dt.date(anchor.year, 1, 1), dt.date(anchor.year, 12, 31)
        prior_start, prior_end = dt.date(anchor.year - 1, 1, 1), start - DAY
    elif kind == "custom":
        start, end = parse_date(selection["start"]), parse_date(selection["end"])
        if end < start or end > today:
            raise ValueError("Choose an ordered date range ending no later than today")
        prior_end = start - DAY
        prior_start = start - DAY * ((end - start).days + 1)
    elif kind == "all":
        start, end = parse_date(earliest) if earliest else today, today
        prior_start = prior_end = None
    else:
        raise ValueError("Unknown period type")
    return kind, start, end, prior_start, prior_end


def aggregate(db, start, end, today):
    if start is None:
        return None
    rows = read_days(db, start.isoformat(), min(end, today).isoformat())
    observed = [row for row in rows if row["observed"]]
    count = max(1, (min(end, today) - start).days + 1)
    total = sum(row["active"] for row in rows)
    apps = {}
    for row in rows:
        for app, value in row["apps"].items():
            apps[app] = apps.get(app, 0) + value
    peak = max(observed, key=lambda row: row["active"], default=None)
    return {"start": start.isoformat(), "end": end.isoformat(), "total": total,
            "average": total / count, "calendar_days": count,
            "observed_days": len(observed), "available": len(observed) == count,
            "peak": {"date": peak["date"], "active": peak["active"]} if peak else None,
            "apps": apps, "rows": rows}


def delta(current, previous, available):
    if not available:
        return {"seconds": None, "percent": None}
    difference = current - previous
    return {"seconds": difference,
            "percent": difference / previous * 100 if previous else None}


def query(db, payload):
    today = parse_date(payload.get("today", dt.date.today().isoformat()))
    earliest = db.execute("SELECT MIN(date) FROM days WHERE observed = 1").fetchone()[0]
    kind, start, end, prior_start, prior_end = periods(payload, today, earliest)
    current = aggregate(db, start, end, today)
    previous = aggregate(db, prior_start, prior_end, today)
    # Imported gaps must not suppress comparisons between genuine recorded totals.
    available = bool(current["observed_days"] and previous and previous["observed_days"])
    reason = ("all_time" if previous is None else "no_current_records" if not current["observed_days"]
              else "no_previous_records" if not previous["observed_days"]
              else "zero_baseline" if previous["total"] == 0 else "recorded_totals")
    comparison = {"available": available, "reason": reason,
                  "current_observed_days": current["observed_days"],
                  "current_calendar_days": current["calendar_days"],
                  "previous_observed_days": previous["observed_days"] if previous else 0,
                  "previous_calendar_days": previous["calendar_days"] if previous else 0}
    previous_apps = previous["apps"] if previous else {}
    apps = [{"id": app, "seconds": current["apps"].get(app, 0),
             "share": current["apps"].get(app, 0) / current["total"] * 100 if current["total"] else 0,
             "delta": delta(current["apps"].get(app, 0), previous_apps.get(app, 0), available)}
            for app in current["apps"].keys() | previous_apps.keys()]
    apps.sort(key=lambda app: (-app["seconds"], app["id"]))
    monthly = kind == "year" or kind in ("all", "custom") and (end - start).days + 1 > 92
    source = {row["date"]: row for row in current.pop("rows")}
    buckets = {}
    cursor = start
    while cursor <= min(end, today):
        date = cursor.isoformat()
        key = date[:7] if monthly else date
        bucket = buckets.setdefault(key, {"date": key, "seconds": 0, "observed_days": 0})
        row = source.get(date)
        if row:
            bucket["seconds"] += row["active"]
            bucket["observed_days"] += row["observed"]
        cursor += DAY
    if previous:
        previous.pop("rows")
    current.pop("apps")
    if previous:
        previous.pop("apps")
    return {"period": kind, "current": current, "previous": previous, "comparison": comparison,
            "total_delta": delta(current["total"], previous["total"] if previous else 0, available),
            "average_delta": delta(current["average"], previous["average"] if previous else 0, available),
            "apps": apps, "chart": list(buckets.values()), "monthly": monthly,
            "last_sync": metadata(db).get("last_sync")}
