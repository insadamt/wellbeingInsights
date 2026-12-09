"""Use the existing calendar, timeline resolution, hourly pacing and seven-period trends for pointing and display reports; depends on pacing.py."""

from keyboard_reports import timeline
from pacing import bucket_sql, comparison_basis, current_hour, range_sql, trend_entries, trend_windows
from periods import periods
from store import parse_date


def bounds(db, request, source, predicate, arguments):
    """(kind, start, end, comparison basis, earliest recorded date) for the selected devices."""
    earliest = db.execute(f"SELECT MIN(date) FROM {source} WHERE {predicate}", arguments).fetchone()[0]
    today = parse_date(request["today"])
    kind, start, end, before, before_end = periods(request, today, earliest)
    basis = comparison_basis(kind, start, end, before, before_end, today, current_hour(request, today), hourly=True)
    return kind, start, end, basis, earliest


def trend_scope(kind, start, request, column="p.date"):
    """(windows, CASE bucket SQL, date-range SQL) for a seven-period trend, or None for custom and all time."""
    windows = trend_windows(kind, start)
    if not windows:
        return None
    return windows, bucket_sql(column, windows), range_sql(column, windows, parse_date(request["today"]))


def trend(windows, rows, keys, earliest, ratios=()):
    """Periods without records count as zero; ratios have no meaningful zero, so they stay null."""
    defaults = {key: None if key in ratios else 0 for key in keys}
    return trend_entries(windows, rows, defaults, earliest)


def bucket(kind, start, end):
    if kind == "day":
        return "hour"
    if (end - start).days > 366:
        return "substr(date,1,4)" if end.year - start.year > 30 else "substr(date,1,7)"
    return "date"


def window(start, end):
    return {"start": str(start), "end": str(end)}


def series(values, start, end, kind):
    return timeline({"trend": dict(values)}, start, end, kind)


def comparison(current, previous):
    if previous is None:
        return {}
    return {key: {"value": value - previous[key],
                  "percent": (value - previous[key]) / previous[key] * 100 if previous[key] else None}
            for key, value in current.items() if value is not None and previous.get(key) is not None}
