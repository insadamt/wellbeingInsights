"""The day's running screen time, noted at every save, so the next day can be compared "by this time yesterday".

Why: DMS keeps one total per day, and no hourly measure matches it (screen focus differs by up to half), so the
only honest source is the total itself, noted while the day runs. Saves happen at most 15 minutes after use, which
bounds how far a value between two notes can be off; where the bounds are wider, as on the first day, there is no
answer. Kept in the metadata table for a week: it is a reading aid, not history, and is not backed up.
Depends only on SQLite.
"""

import datetime as dt
import json

PREFIX = "running:"
DAYS_KEPT = 8
DAY_MINUTES = 24 * 60
# Widest gap between the lowest and highest possible value that still counts as known, in seconds.
TOLERANCE = 20 * 60


def current_minute(payload, today):
    """Minute of the local day "now" means for this request; a historical `today` has already ended."""
    minute = payload.get("now_minute")
    if minute is None:
        now = dt.datetime.now()
        return now.hour * 60 + now.minute if today == now.date() else DAY_MINUTES
    if type(minute) is not int or not 0 <= minute <= DAY_MINUTES:
        raise ValueError("Invalid minute")
    return minute


def note(db, date, minute, total):
    """Add today's total at this minute and drop notes older than a week."""
    if minute >= DAY_MINUTES:
        return
    notes = [item for item in _notes(db, date) if item[0] < minute] + [[minute, total]]
    db.execute("INSERT OR REPLACE INTO metadata VALUES (?,?)", (PREFIX + str(date), json.dumps(notes, separators=(",", ":"))))
    oldest = dt.date.fromisoformat(str(date)) - dt.timedelta(days=DAYS_KEPT)
    db.execute("DELETE FROM metadata WHERE key LIKE ? AND key<?", (PREFIX + "%", PREFIX + str(oldest)))


def _notes(db, date):
    row = db.execute("SELECT value FROM metadata WHERE key=?", (PREFIX + str(date),)).fetchone()
    return json.loads(row[0]) if row else []


def running_totals(db, date):
    """[[minute, total], …] of a finished day, from midnight to its final total; empty when nothing was noted."""
    notes = _notes(db, date)
    final = db.execute("SELECT active FROM days WHERE date=? AND observed=1", (str(date),)).fetchone()
    return [[0, 0], *notes, [DAY_MINUTES, final[0]]] if notes and final else []


def total_between(points, minute):
    """Total at a minute, or None when the notes around it leave too much open.

    Use cannot run faster than the clock, which bounds the value from both notes; the middle of the bounds is used.
    """
    for (before, low), (after, high) in zip(points, points[1:]):
        if before <= minute <= after:
            least = max(low, high - (after - minute) * 60)
            most = min(high, low + (minute - before) * 60)
            return round((least + most) / 2) if 0 <= most - least <= TOLERANCE else None
    return None


def total_at(db, date, minute):
    return total_between(running_totals(db, date), minute)
