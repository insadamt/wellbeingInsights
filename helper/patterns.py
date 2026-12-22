"""When activity happens: chart resolution, the previous period's values, a weekday-by-hour rhythm and a year of days.

Why: every chart draws the previous period behind the current one, and longer periods add a grid
of weekday and hour plus a calendar of days. All reports align them here, as lists indexed by hour,
weekday, day or month, so the UI can overlay them without matching dates. Time that was never
recorded stays null, never zero. Depends on periods.py.
"""

from periods import DAY, month_start

HOURS = 24
WEEKDAYS = 7
# Beyond a quarter, daily bars are thinner than a readable mark.
LONGEST_DAILY = 92
LONGEST_MONTHLY = 366 * 6


def resolution(kind, start, end):
    """Bucket size of a period's chart: hour, date, month or year."""
    if kind == "day":
        return "hour"
    if kind == "year":
        return "month"
    days = (end - start).days + 1
    return "date" if days <= LONGEST_DAILY else "month" if days <= LONGEST_MONTHLY else "year"


def bucket_sql(resolution_name, date="date", hour="hour"):
    """SQL expression matching the keys of bucket_keys()."""
    return {"hour": hour, "date": date, "month": f"substr({date},1,7)", "year": f"substr({date},1,4)"}[resolution_name]


def bucket_keys(resolution_name, start, end):
    """[(key, first day, last day)] of every bucket in the period, including the ones without records."""
    if resolution_name == "hour":
        return [(hour, start, start) for hour in range(HOURS)]
    if resolution_name == "date":
        return [(str(day), day, day) for day in (start + DAY * offset for offset in range((end - start).days + 1))]
    yearly = resolution_name == "year"
    first, keys = start.replace(month=1 if yearly else start.month, day=1), []
    while first <= end:
        following = month_start(first, 12 if yearly else 1)
        keys.append((str(first)[:4] if yearly else str(first)[:7], first, following - DAY))
        first = following
    return keys


def aligned(values, length):
    """Previous values cut or padded to the current chart, so bar N is the same point of both periods."""
    return [*values[:length], *[None] * (length - len(values))]


def recorded_days(start, end, today, earliest):
    """The part of a period that could have been recorded, or None when nothing could."""
    if not earliest:
        return None
    first, last = max(str(start), str(earliest)), min(str(end), str(today))
    return (first, last) if first <= last else None


def rhythm(db, source, value, where, args, span, date="date", hour="hour"):
    """Totals per weekday (Sunday first) and hour, with how many calendar days stand behind each weekday."""
    from store import parse_date
    if span is None:
        return None
    grid = [[None] * HOURS for _ in range(WEEKDAYS)]
    for weekday, at, total in db.execute(f"""SELECT CAST(strftime('%w',{date}) AS INTEGER),{hour},{value} FROM {source}
            WHERE {where} AND {date} BETWEEN ? AND ? GROUP BY 1,2""", (*args, *span)):
        grid[weekday][at] = total
    first, last = map(parse_date, span)
    whole, rest = divmod((last - first).days + 1, WEEKDAYS)
    days = [whole] * WEEKDAYS
    for offset in range(rest):
        days[(first.weekday() + 1 + offset) % WEEKDAYS] += 1
    return {"grid": grid, "days": days}


def calendar(rows, start, end):
    """One value per day of a year, null where nothing was recorded."""
    values = dict(rows)
    return [values.get(str(start + DAY * offset)) for offset in range((end - start).days + 1)]
