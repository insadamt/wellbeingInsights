"""Calendar ranges and automatic full-period deltas; depends on the archive store."""

import calendar
import datetime as dt

from store import parse_date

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

