"""Keep the daily totals of several computers apart, so an archive that moves between them counts each one once.

Why: DMS reports a running total per day, and the archive replaces a day's last total with the next one. That is right
for one computer. After a restore the archive may hold another computer's totals: replacing those would lose its time,
and adding this computer's totals again when the archive comes back would count them twice. So the totals of other
computers are set aside here, as a part of `days.offset_*`, and taken up again when their own DMS reports them.
DMS never changes a finished day, so equal finished days tell which computer reports; nothing about it is stored.
The table appears with the first move and raises no schema version, so an older plugin can still open the archive.
Depends on store.py.
"""

from collections import defaultdict
import json
import uuid

from store import RESTORED, continues, set_metadata, validate_day

TABLE = """CREATE TABLE IF NOT EXISTS computer_days(computer TEXT NOT NULL, date TEXT NOT NULL REFERENCES days(date) ON DELETE CASCADE,
    active INTEGER NOT NULL CHECK(active>0), apps TEXT NOT NULL, PRIMARY KEY(computer,date)) WITHOUT ROWID"""


# ============================================================
# Recognising a computer
# ============================================================

def mostly_equal(readings, reported):
    """Most finished days show the same total. The last day may still have been running, so it proves nothing."""
    finished = [reported[date]["active"] == active for date, active, _ in readings if date in reported][:-1]
    return sum(finished) * 2 > len(finished)


def same_computer(readings, reported):
    """Whether these totals are earlier ones of the DMS that reports now."""
    shared = [(reported[date], active, apps) for date, active, apps in readings if date in reported]
    # Without a finished day to compare, a running total has at least not shrunk anywhere.
    return mostly_equal(readings, reported) or bool(shared) and all(continues(active, apps, day) for day, active, apps in shared)


# ============================================================
# Moving totals between "this computer" and "set aside"
# ============================================================

def added(first, second, sign=1):
    apps = {app: first.get(app, 0) + sign * second.get(app, 0) for app in first.keys() | second.keys()}
    return {app: seconds for app, seconds in apps.items() if seconds}


def own_days(db):
    return [(row["date"], row["source_active"], json.loads(row["source_apps"])) for row in
            db.execute("SELECT date,source_active,source_apps FROM days WHERE source_active>0 ORDER BY date")]


def computer_days(db):
    """{computer: [(date, active, apps)]}, oldest day first."""
    result = defaultdict(list)
    if db.execute("SELECT 1 FROM sqlite_master WHERE name='computer_days'").fetchone():
        for computer, date, active, apps in db.execute("SELECT computer,date,active,apps FROM computer_days ORDER BY computer,date"):
            result[computer].append((date, active, json.loads(apps)))
    return result


def set_aside(db):
    db.execute(TABLE)
    computer = uuid.uuid4().hex
    for date, active, apps in own_days(db):
        db.execute("INSERT INTO computer_days VALUES (?,?,?,?)", (computer, date, active, json.dumps(apps)))
        held = db.execute("SELECT offset_active,offset_apps FROM days WHERE date=?", (date,)).fetchone()
        db.execute("UPDATE days SET source_active=0,source_apps='{}',offset_active=?,offset_apps=? WHERE date=?",
                   (held[0] + active, json.dumps(added(json.loads(held[1]), apps)), date))


def take_up(db, readings):
    for date, active, apps in readings:
        held = db.execute("SELECT offset_active,offset_apps FROM days WHERE date=?", (date,)).fetchone()
        db.execute("UPDATE days SET source_active=?,source_apps=?,offset_active=?,offset_apps=? WHERE date=?",
                   (active, json.dumps(apps), held[0] - active, json.dumps(added(json.loads(held[1]), apps, -1)), date))


def named_days(db):
    """{date: (active, apps)} of everything that was set aside with its computer."""
    days = defaultdict(lambda: (0, {}))
    for readings in computer_days(db).values():
        for date, active, apps in readings:
            days[date] = days[date][0] + active, added(days[date][1], apps)
    return days


def unnamed_days(db):
    """What is set aside without a computer: earlier resets of DMS, and moves made by versions that kept no list."""
    named = named_days(db)
    rest = [(row["date"], row["offset_active"] - named[row["date"]][0], added(json.loads(row["offset_apps"]), named[row["date"]][1], -1))
            for row in db.execute("SELECT date,offset_active,offset_apps FROM days WHERE offset_active>0 ORDER BY date")]
    return [reading for reading in rest if reading[1] > 0]


def drop_recounts(db, days):
    """Take back what versions before this one counted twice, when a counter that came back short looked like a new one.

    A reset makes DMS forget every day. While it still reports an earlier day exactly as the archive saved it, it was never
    reset since, so whatever was set aside for a later day and fits into that day's counter is a part of it.
    """
    reported = {day["date"]: day for day in days}
    known = next((date for date, active, _ in own_days(db) if date in reported and reported[date]["active"] == active), None)
    for date, active, apps in unnamed_days(db):
        if known is not None and known < date and date in reported and continues(active, apps, reported[date]):
            held = db.execute("SELECT offset_active,offset_apps FROM days WHERE date=?", (date,)).fetchone()
            db.execute("UPDATE days SET offset_active=?,offset_apps=? WHERE date=?",
                       (held[0] - active, json.dumps(added(json.loads(held[1]), apps, -1)), date))


def settle(db, days):
    """DMS's first report after a restore, inside the import's transaction: sort out whose totals the archive holds."""
    reported = {day["date"]: day for day in days}
    if not same_computer(own_days(db), reported):
        set_aside(db)
        for computer, readings in computer_days(db).items():
            if same_computer(readings, reported):
                db.execute("DELETE FROM computer_days WHERE computer=?", (computer,))
                take_up(db, readings)
                break
        else:
            unnamed = unnamed_days(db)
            if len(unnamed) > 1 and mostly_equal(unnamed, reported):
                take_up(db, [reading for reading in unnamed if same_computer([reading], reported)])
    db.execute("DELETE FROM metadata WHERE key=?", (RESTORED,))


# ============================================================
# Backup
# ============================================================

def backup_data(db):
    return [[computer, *reading] for computer, readings in computer_days(db).items() for reading in readings]


def restore(candidate, rows):
    """Rows of a backup, checked against the days they are a part of; the next report of DMS settles whose they are."""
    from device_store import opaque

    set_metadata(candidate, RESTORED, 1)
    if not isinstance(rows, list):
        raise ValueError("Invalid computers in the backup")
    if rows:
        candidate.execute(TABLE)
    for computer, date, active, apps in rows:
        day = validate_day({"date": date, "active": active, "apps": apps})
        candidate.execute("INSERT INTO computer_days VALUES (?,?,?,?)", (opaque(computer), date, active, json.dumps(day["apps"])))
    for date, (active, apps) in named_days(candidate).items():
        held = candidate.execute("SELECT offset_active,offset_apps FROM days WHERE date=?", (date,)).fetchone()
        fixed = json.loads(held[1])
        if active > held[0] or any(seconds > fixed.get(app, 0) for app, seconds in apps.items()):
            raise ValueError("Inconsistent computers in the backup")


def clear(db):
    db.execute("DROP TABLE IF EXISTS computer_days")
