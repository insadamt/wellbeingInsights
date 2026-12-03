"""Use the existing calendar and timeline resolution for pointing and display reports."""

from keyboard_reports import timeline
from periods import periods
from store import parse_date


def bounds(db, request, source, predicate, arguments):
    earliest = db.execute(f"SELECT MIN(date) FROM {source} WHERE {predicate}", arguments).fetchone()[0]
    return periods(request, parse_date(request["today"]), earliest)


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
