"""Store physical keyboard identities and hourly counts in the shared SQLite archive."""

import datetime as dt
import json
import re

OPAQUE_ID = re.compile("[a-f0-9]{32,64}")
TABLES = ("keyboard_groups", "keyboard_sources", "keyboard_hours", "keyboard_counts")
SCHEMA = (
    "CREATE TABLE keyboard_groups(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)",
    """CREATE TABLE keyboard_sources(source_key INTEGER PRIMARY KEY, id TEXT UNIQUE NOT NULL, name TEXT NOT NULL,
        alias TEXT NOT NULL DEFAULT '', group_id INTEGER REFERENCES keyboard_groups(id))""",
    """CREATE TABLE keyboard_hours(source INTEGER REFERENCES keyboard_sources(source_key) ON DELETE CASCADE,
        date TEXT, hour INTEGER, utc_offset INTEGER, PRIMARY KEY(source,date,hour,utc_offset)) WITHOUT ROWID""",
    """CREATE TABLE keyboard_counts(source INTEGER, date TEXT, hour INTEGER, utc_offset INTEGER,
        code INTEGER, presses INTEGER NOT NULL CHECK(typeof(presses)='integer' AND presses>0),
        PRIMARY KEY(source,date,hour,utc_offset,code), FOREIGN KEY(source,date,hour,utc_offset)
        REFERENCES keyboard_hours(source,date,hour,utc_offset) ON DELETE CASCADE) WITHOUT ROWID""",
    "CREATE INDEX keyboard_hours_date ON keyboard_hours(date,source,hour)",
    "CREATE INDEX keyboard_counts_date ON keyboard_counts(date,source,hour)",
    "CREATE TABLE keyboard_receipt(slot INTEGER PRIMARY KEY CHECK(slot=1), session TEXT NOT NULL, sequence INTEGER NOT NULL)",
)


def opaque(value):
    if not isinstance(value, str) or not OPAQUE_ID.fullmatch(value):
        raise ValueError("Invalid keyboard identity")
    return value


def name(value, optional=False):
    if not isinstance(value, str):
        raise ValueError("Enter a keyboard name")
    value = value.strip()
    if len(value) > 120 or (not optional and not value) or any(not char.isprintable() for char in value):
        raise ValueError("Enter a keyboard name of up to 120 printable characters")
    return value


def integer(value, low, high):
    if type(value) is not int or not low <= value <= high:
        raise ValueError("Invalid keyboard counter")
    return value


def key_code(value):
    code = integer(value, 1, 0x2ff)
    if 0x100 <= code < 0x160 or 0x220 <= code <= 0x223 or 0x2c0 <= code:
        raise ValueError("Button codes are outside the keyboard archive")
    return code


def counters(source, entries):
    if not isinstance(entries, list):
        raise ValueError("Invalid keyboard hours")
    seen = set()
    for entry in entries:
        date = dt.date.fromisoformat(entry["date"]).isoformat()
        hour = integer(entry["hour"], 0, 23)
        offset = integer(entry["utc_offset"], -86399, 86399)
        key = (source, date, hour, offset)
        if key in seen or not isinstance(entry["counts"], dict):
            raise ValueError("Invalid keyboard hour")
        seen.add(key)
        values = []
        for code, presses in entry["counts"].items():
            number = key_code(int(code))
            if str(number) != code:
                raise ValueError("Invalid keyboard code")
            values.append((*key, number, integer(presses, 1, 2**63 - 1)))
        yield key, values


def begin(db, request):
    session = opaque(request["session"])
    with db:
        db.execute("""INSERT INTO keyboard_receipt VALUES(1,?,0)
                      ON CONFLICT(slot) DO UPDATE SET session=excluded.session, sequence=0
                      WHERE keyboard_receipt.session<>excluded.session""", (session,))
    return {}


def record(db, request):
    session = opaque(request["session"])
    sequence = integer(request["sequence"], 1, 2**53 - 1)
    devices = request["devices"]
    if not isinstance(devices, list) or len(devices) > 64:
        raise ValueError("Invalid keyboard batch")
    with db:
        db.execute("BEGIN IMMEDIATE")
        receipt = db.execute("SELECT session,sequence FROM keyboard_receipt WHERE slot=1").fetchone()
        if receipt is None or receipt["session"] != session:
            raise ValueError("Keyboard session expired")
        if sequence <= receipt["sequence"]:
            return {"duplicate": True}
        if sequence != receipt["sequence"] + 1:
            raise ValueError("Missing keyboard batch")
        sources = set()
        changed = False
        for entry in devices:
            source, display = opaque(entry["id"]), name(entry["name"])
            hours = entry["hours"]
            if source in sources or not isinstance(hours, list) or len(hours) > 8:
                raise ValueError("Invalid keyboard batch")
            sources.add(source)
            changed |= bool(db.execute("""INSERT INTO keyboard_sources(id,name) VALUES (?,?)
                ON CONFLICT(id) DO UPDATE SET name=excluded.name WHERE name<>excluded.name""", (source, display)).rowcount)
            source_key = db.execute("SELECT source_key FROM keyboard_sources WHERE id=?", (source,)).fetchone()[0]
            for key, values in counters(source_key, hours):
                changed |= bool(db.execute("INSERT OR IGNORE INTO keyboard_hours VALUES(?,?,?,?)", key).rowcount or values)
                db.executemany("""INSERT INTO keyboard_counts VALUES(?,?,?,?,?,?)
                    ON CONFLICT(source,date,hour,utc_offset,code) DO UPDATE
                    SET presses=presses+excluded.presses""", values)
        db.execute("UPDATE keyboard_receipt SET sequence=? WHERE slot=1", (sequence,))
    return {"changed": changed}


def manage(db, request):
    operation = request["operation"]
    with db:
        db.execute("BEGIN IMMEDIATE")
        if operation == "keyboard_merge":
            members = request["members"]
            if not isinstance(members, list) or not 2 <= len(members) <= 64 or len(set(members)) != len(members):
                raise ValueError("Choose at least two separate keyboards")
            for member in members:
                row = db.execute("SELECT group_id FROM keyboard_sources WHERE id=?", (opaque(member),)).fetchone()
                if row is None or row["group_id"] is not None:
                    raise ValueError("The keyboard selection changed")
            group = db.execute("INSERT INTO keyboard_groups(name) VALUES(?)", (name(request["name"]),)).lastrowid
            db.executemany("UPDATE keyboard_sources SET group_id=? WHERE id=?", ((group, member) for member in members))
            return {"selection": "group:" + str(group)}
        target = request["device"]
        if target.startswith("group:"):
            group = integer(int(target.removeprefix("group:")), 1, 2**53 - 1)
            if operation == "keyboard_unmerge":
                db.execute("UPDATE keyboard_sources SET group_id=NULL WHERE group_id=?", (group,))
                changed = db.execute("DELETE FROM keyboard_groups WHERE id=?", (group,))
            else:
                changed = db.execute("UPDATE keyboard_groups SET name=? WHERE id=?", (name(request["name"]), group))
        elif operation == "keyboard_rename":
            changed = db.execute("UPDATE keyboard_sources SET alias=? WHERE id=?",
                                 (name(request["name"], optional=True), opaque(target)))
        else:
            raise ValueError("Choose a merged keyboard")
        if changed.rowcount != 1:
            raise ValueError("Keyboard no longer available")
    return {"selection": "" if operation == "keyboard_unmerge" else target}


def write_backup(db, stream):
    queries = {
        "keyboard_groups": "SELECT id,name FROM keyboard_groups ORDER BY id",
        "keyboard_sources": "SELECT id,name,alias,group_id FROM keyboard_sources ORDER BY id",
        "keyboard_hours": """SELECT id,date,hour,utc_offset FROM keyboard_hours
                             JOIN keyboard_sources ON source=source_key ORDER BY id,date,hour,utc_offset""",
        "keyboard_counts": """SELECT id,date,hour,utc_offset,code,presses FROM keyboard_counts
                              JOIN keyboard_sources ON source=source_key ORDER BY id,date,hour,utc_offset,code""",
    }
    for table_index, (table, query) in enumerate(queries.items()):
        stream.write(("," if table_index else "") + json.dumps(table) + ":[")
        for index, row in enumerate(db.execute(query)):
            stream.write(("," if index else "") + json.dumps(list(row), ensure_ascii=False))
        stream.write("]")


def restore_backup(db, data):
    from itertools import groupby

    if not isinstance(data, dict) or set(data) != set(TABLES) or any(not isinstance(rows, list) for rows in data.values()):
        raise ValueError("Invalid keyboard backup")
    db.executemany("INSERT INTO keyboard_groups VALUES(?,?)",
                   ((integer(group, 1, 2**53 - 1), name(label)) for group, label in data["keyboard_groups"]))
    db.executemany("INSERT INTO keyboard_sources(id,name,alias,group_id) VALUES(?,?,?,?)",
                   ((opaque(source), name(label), name(alias, optional=True),
                     None if group is None else integer(group, 1, 2**53 - 1))
                    for source, label, alias, group in data["keyboard_sources"]))
    source_keys = dict(db.execute("SELECT id,source_key FROM keyboard_sources"))
    for source, hours in groupby(data["keyboard_hours"], key=lambda row: row[0]):
        entries = ({"date": date, "hour": hour, "utc_offset": offset, "counts": {}} for _, date, hour, offset in hours)
        db.executemany("INSERT INTO keyboard_hours VALUES(?,?,?,?)",
                       (key for key, _ in counters(source_keys[opaque(source)], list(entries))))
    db.executemany("INSERT INTO keyboard_counts VALUES(?,?,?,?,?,?)",
                   ((source_keys[opaque(source)], dt.date.fromisoformat(date).isoformat(), integer(hour, 0, 23),
                     integer(offset, -86399, 86399), key_code(code), integer(presses, 1, 2**63 - 1))
                    for source, date, hour, offset, code, presses in data["keyboard_counts"]))
    if db.execute("""SELECT 1 FROM keyboard_groups LEFT JOIN keyboard_sources
        ON group_id=keyboard_groups.id GROUP BY keyboard_groups.id HAVING COUNT(keyboard_sources.id)<2""").fetchone():
        raise ValueError("Invalid keyboard group")
