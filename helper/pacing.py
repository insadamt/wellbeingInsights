"""Comparison basis and seven-period trend windows shared by every report; depends on periods.py.

An earlier window is compared with whatever was recorded in it, also when that is only a part of its days.
A period that still runs meets the same stretch of the earlier one, or all of it when the request says so ("whole").
"""

import datetime as dt
import os
from typing import NamedTuple

from periods import DAY, month_start

CALENDAR_KINDS = ("day", "week", "month", "year")
TREND_LENGTH = 7


class Basis(NamedTuple):
    mode: str
    start: dt.date | None
    end: dt.date | None
    until_hour: int | None
    # Whether the earlier window was cut short, so it is no longer a whole calendar period.
    cut: bool = False
    # Whether a period that still runs meets all of the earlier one.
    whole: bool = False

    def payload(self):
        payload = {"mode": self.mode, "prior_start": str(self.start) if self.start else None,
                   "prior_end": str(self.end) if self.end else None, "until_hour": self.until_hour}
        if self.whole:
            payload["whole"] = True
        return payload


def whole_before(request):
    """Whether the request wants a running period set against all of the one before it."""
    choice = request.get("compare", "point")
    if choice not in ("point", "whole"):
        raise ValueError("Invalid comparison")
    return choice == "whole"


def marked(change, whole):
    """A running total below all of the period before is not less, only not there yet; "open" lets the interface say so.

    For figures that add up. An average can really be lower at any moment, so its change stays as it is.
    """
    if whole and change is not None and (change.get("seconds", change.get("value")) or 0) < 0:
        return {**change, "open": True}
    return change


def current_hour(payload, today):
    """The local hour that "now" means for this request; a historical `today` has already ended."""
    hour = payload.get("now_hour")
    if hour is None:
        # UI fixtures seed hour-12 data at any wall-clock time; they pin "now" so pacing stays deterministic.
        pinned = os.environ.get("DIGITAL_ACTIVITY_NOW_HOUR")
        if pinned is not None and today == dt.date.today():
            return int(pinned)
        return dt.datetime.now().hour if today == dt.date.today() else 23
    if type(hour) is not int or not 0 <= hour <= 23:
        raise ValueError("Invalid hour")
    return hour


def comparison_basis(kind, start, end, prior_start, prior_end, today, now_hour, hourly, whole=False):
    """The previous window cut at the point the current period has reached, or all of it when `whole` is chosen.

    A window without any record keeps its mode and simply has nothing to compare.
    """
    if prior_start is None:
        return Basis("none", None, None, None)
    if kind not in CALENDAR_KINDS or not start <= today <= end:
        return Basis("full", prior_start, prior_end, None)
    if whole:
        return Basis("whole", prior_start, prior_end, None, whole=True)
    if kind == "day" and not hourly:
        # Daily totals cannot be split at the current hour; the UI shows the previous total instead.
        return Basis("full_partial", prior_start, prior_end, None)
    last = prior_start + (today - start)
    if last > prior_end:
        # A shorter previous month or year has already fully elapsed by this point.
        return Basis("elapsed", prior_start, prior_end, None, cut=True)
    return Basis("elapsed", prior_start, last, now_hour if hourly else None, cut=True)


def hour_cut(basis, date_column="date", hour_column="hour"):
    """SQL fragment dropping hours after `until_hour` on the last prior day; dates and hours are inlined because both are validated values."""
    if basis.until_hour is None:
        return ""
    return f" AND ({date_column}<'{basis.end.isoformat()}' OR {hour_column}<={int(basis.until_hour)})"


def trend_windows(kind, start):
    """The seven consecutive periods of the selection's kind, oldest first, ending with the selected one."""
    if kind not in CALENDAR_KINDS:
        return []
    windows = []
    for back in range(TREND_LENGTH - 1, -1, -1):
        if kind == "day":
            first = last = start - DAY * back
        elif kind == "week":
            first = start - DAY * (7 * back)
            last = first + DAY * 6
        elif kind == "month":
            first = month_start(start, -back)
            last = month_start(start, 1 - back) - DAY
        else:
            first, last = dt.date(start.year - back, 1, 1), dt.date(start.year - back, 12, 31)
        windows.append((first, last))
    return windows


def bucket_sql(column, windows):
    """CASE expression mapping a date column to its trend window index (0 is the oldest)."""
    branches = " ".join(f"WHEN {column}<'{first.isoformat()}' THEN {index - 1}"
                        for index, (first, _) in enumerate(windows) if index)
    return f"CASE {branches} ELSE {len(windows) - 1} END"


def range_sql(column, windows, today):
    """Inclusive date range covering every trend window up to today."""
    return f"{column} BETWEEN '{windows[0][0].isoformat()}' AND '{min(windows[-1][1], today).isoformat()}'"


def trend_entries(windows, rows, defaults, earliest):
    """Trend entries from {index: values}; windows ending before the first record are flagged unobserved."""
    entries = []
    for index, (first, last) in enumerate(windows):
        values = dict(defaults)
        values.update(rows.get(index, {}))
        entries.append({"start": str(first), "end": str(last), "values": values,
                        "observed": earliest is not None and str(last) >= str(earliest)})
    return entries


def grouped(db, sql, args, keys):
    """Run a query whose first column is the trend bucket and return {bucket: {key: value}}."""
    return {row[0]: {key: row[index + 1] for index, key in enumerate(keys)} for row in db.execute(sql, args)}
