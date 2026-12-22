"""Use the existing calendar, timeline resolution, hourly pacing, previous-period values and seven-period trends for pointing and display reports; depends on pacing.py and patterns.py."""

from keyboard_reports import bucket_values, timeline
from pacing import bucket_sql, comparison_basis, current_hour, marked, range_sql, trend_entries, trend_windows, whole_before
from patterns import aligned, bucket_sql as chart_bucket, calendar, recorded_days, resolution, rhythm
from periods import periods
from store import parse_date


# Figures that do not add up over a period, so a lower one is lower at any moment of it.
AVERAGES = ("click_rate", "average_session")


def bounds(db, request, source, predicate, arguments):
    """(kind, start, end, comparison basis, earliest recorded date, full previous window) for the selected devices."""
    earliest = db.execute(f"SELECT MIN(date) FROM {source} WHERE {predicate}", arguments).fetchone()[0]
    today = parse_date(request["today"])
    kind, start, end, before, before_end = periods(request, today, earliest)
    basis = comparison_basis(kind, start, end, before, before_end, today, current_hour(request, today), hourly=True, recorded_from=earliest,
                             whole=whole_before(request))
    return kind, start, end, basis, earliest, (before, before_end)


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
    return chart_bucket(resolution(kind, start, end))


def patterns(db, source, value, predicate, args, period, prior, today, earliest, date="p.date", hour="p.hour"):
    """The previous period's chart values, the weekday-by-hour rhythm and, for a year, one value per day."""
    kind, start, end = period

    def values(expression, first, last):
        return db.execute(f"""SELECT {expression},{value} FROM {source} WHERE {predicate}
            AND {date} BETWEEN ? AND ? GROUP BY 1""", (*args, str(first), str(last)))

    expression = chart_bucket(resolution(kind, start, end), date, hour)
    points = len(series({}, start, end, kind))
    before, before_end = prior
    span = recorded_days(start, end, today, earliest)
    return {"ghost": aligned(bucket_values(series(values(expression, before, before_end), before, before_end, kind)), points) if before else [],
            "rhythm": rhythm(db, source, value, predicate, args, span, date, hour) if kind != "day" else None,
            "calendar": calendar(values(date, start, end), start, end) if kind == "year" else None}


def window(start, end):
    return {"start": str(start), "end": str(end)}


def series(values, start, end, kind):
    return timeline({"trend": dict(values)}, start, end, kind)


def comparison(current, previous, whole=False):
    if previous is None:
        return {}
    return {key: marked({"value": value - previous[key],
                         "percent": (value - previous[key]) / previous[key] * 100 if previous[key] else None}, whole and key not in AVERAGES)
            for key, value in current.items() if value is not None and previous.get(key) is not None}
