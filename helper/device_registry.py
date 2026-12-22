"""Persist user-defined devices and immutable source assignments in the shared SQLite archive."""

import uuid

from device_store import name, opaque

TABLES = ("device_entities", "device_links", "device_connections", "device_interfaces", "device_legacy_sources", "device_observer")
SCHEMA = (
    """CREATE TABLE device_entities(id TEXT PRIMARY KEY, name TEXT NOT NULL,
       kind TEXT NOT NULL CHECK(kind IN ('keyboard','mouse','touchpad','screen')))""",
    """CREATE TABLE device_links(scope TEXT NOT NULL CHECK(scope IN ('keyboard','pointing','screen')),
       source TEXT NOT NULL, device TEXT NOT NULL REFERENCES device_entities(id),
       PRIMARY KEY(scope,source)) WITHOUT ROWID""",
    """CREATE TABLE device_connections(id TEXT PRIMARY KEY, name TEXT NOT NULL, transport TEXT NOT NULL,
       parent TEXT NOT NULL, present INTEGER NOT NULL DEFAULT 0, detected_since TEXT,
       last_connected TEXT, last_seen TEXT, uncertain INTEGER NOT NULL DEFAULT 1,
       user_transport TEXT NOT NULL DEFAULT '' CHECK(user_transport IN ('','usb','dongle')))""",
    """CREATE TABLE device_interfaces(connection TEXT REFERENCES device_connections(id) ON DELETE CASCADE,
       scope TEXT NOT NULL, source TEXT NOT NULL, name TEXT NOT NULL, kind TEXT NOT NULL,
       PRIMARY KEY(connection,scope,source)) WITHOUT ROWID""",
    "CREATE TABLE device_legacy_sources(source TEXT PRIMARY KEY, claimed INTEGER NOT NULL DEFAULT 0)",
    """CREATE TABLE device_observer(slot INTEGER PRIMARY KEY CHECK(slot=1), session TEXT NOT NULL,
       sequence INTEGER NOT NULL, observed_at TEXT NOT NULL, available INTEGER NOT NULL)""",
)


def kind(value):
    if value not in ("keyboard", "mouse", "touchpad", "screen"):
        raise ValueError("Choose Keyboard, Mouse, Touchpad, or Screen")
    return value


def create_entity(db, label, device_kind):
    identifier = uuid.uuid4().hex
    db.execute("INSERT INTO device_entities VALUES(?,?,?)", (identifier, name(label, device_name="device"), kind(device_kind)))
    return identifier


def migrate_legacy(db):
    # Existing groups become one approved device while the original source counters stay intact.
    for scope in ("keyboard", "pointing"):
        groups = {}
        rows = db.execute(f"""SELECT s.id, COALESCE(NULLIF(s.alias,''),s.name) label, s.group_id,
            g.name group_name {',s.kind' if scope == 'pointing' else ''}
            FROM {scope}_sources s LEFT JOIN {scope}_groups g ON g.id=s.group_id""").fetchall()
        for row in rows:
            if db.execute("SELECT 1 FROM device_links WHERE scope=? AND source=?", (scope, row["id"])).fetchone():
                continue
            device_kind = row["kind"] if scope == "pointing" else "keyboard"
            group = row["group_id"]
            identifier = groups.get(group) if group is not None else None
            if identifier is None:
                identifier = create_entity(db, row["group_name"] if group is not None else row["label"], device_kind)
                if group is not None:
                    groups[group] = identifier
            db.execute("INSERT INTO device_links VALUES(?,?,?)", (scope, row["id"], identifier))
            if scope == "keyboard":
                db.execute("INSERT OR IGNORE INTO device_legacy_sources(source) VALUES(?)", (row["id"],))


# ============================================================
# Hardware ownership
# ============================================================

HARDWARE_TABLES = ("device_hardware", "device_history", "device_evidence")
HARDWARE_SCHEMA = (
    """CREATE TABLE device_hardware(id TEXT PRIMARY KEY, name TEXT NOT NULL,
       kind TEXT NOT NULL CHECK(kind IN ('keyboard','mouse','touchpad','screen')),
       transport TEXT NOT NULL CHECK(transport IN ('usb','bluetooth','unknown')),
       device TEXT REFERENCES device_entities(id), original_device TEXT REFERENCES device_entities(id),
       legacy INTEGER NOT NULL DEFAULT 0 CHECK(legacy IN (0,1)),
       present INTEGER NOT NULL DEFAULT 0 CHECK(present IN (0,1)), last_seen TEXT,
       CHECK((device IS NULL)=(original_device IS NULL)))""",
    "CREATE INDEX device_hardware_owner ON device_hardware(device,id)",
    """CREATE TABLE device_history(scope TEXT NOT NULL CHECK(scope IN ('keyboard','pointing','screen')),
       source TEXT NOT NULL, hardware TEXT NOT NULL REFERENCES device_hardware(id),
       reader INTEGER NOT NULL DEFAULT 0 CHECK(reader IN (0,1)), PRIMARY KEY(scope,source)) WITHOUT ROWID""",
    "CREATE INDEX device_history_hardware ON device_history(hardware,scope,source)",
    """CREATE TABLE device_evidence(scope TEXT NOT NULL CHECK(scope IN ('keyboard','pointing','screen')),
       source TEXT NOT NULL, hardware TEXT NOT NULL REFERENCES device_hardware(id),
       PRIMARY KEY(scope,source,hardware)) WITHOUT ROWID""",
)


def promote_legacy_history(db):
    # Keep each saved device and its source coverage intact until exact hardware evidence appears.
    for row in db.execute("""SELECT DISTINCT e.id,e.name,e.kind FROM device_entities e
                            JOIN device_links l ON l.device=e.id"""):
        identifier = uuid.uuid5(uuid.NAMESPACE_URL, "digital-activity:legacy:" + row["id"]).hex
        db.execute("INSERT INTO device_hardware VALUES(?,?,?,'unknown',?,?,1,0,NULL)",
                   (identifier, row["name"], row["kind"], row["id"], row["id"]))
        db.execute("""INSERT INTO device_history(scope,source,hardware)
                    SELECT scope,source,? FROM device_links WHERE device=?""", (identifier, row["id"]))
    db.execute("DELETE FROM device_links")
    db.execute("DELETE FROM device_observer")


def approved(db):
    # Saving a physical device approves its eligible readers across activity types.
    return [row[0] for row in db.execute("""SELECT source FROM device_history h
        JOIN device_hardware m ON m.id=h.hardware
        WHERE h.scope='keyboard' AND h.reader=1 AND m.device IS NOT NULL ORDER BY source""")]


def approved_pointers(db):
    return [row[0] for row in db.execute("""SELECT source FROM device_history h
        JOIN device_hardware m ON m.id=h.hardware
        WHERE h.scope='pointing' AND h.reader=1 AND m.device IS NOT NULL
        ORDER BY source""")]


def chosen_kind(request, detected):
    selected = kind(request.get("kind", detected))
    if (selected == "screen") != (detected == "screen"):
        raise ValueError("Screens and physical input devices use different activity")
    return selected


def membership(db, device):
    return ",".join(row[0] for row in db.execute(
        "SELECT id FROM device_hardware WHERE device=? ORDER BY id", (device,)))


def reviewed_device(db, identifier, signature):
    identifier = opaque(identifier)
    current = membership(db, identifier)
    if not current or current != signature:
        raise ValueError("Device changed. Review it again.")
    return db.execute("SELECT * FROM device_entities WHERE id=?", (identifier,)).fetchone()


def add_device(db, request):
    hardware = opaque(request["hardware"])
    row = db.execute("""SELECT kind,name FROM device_hardware
        WHERE id=? AND device IS NULL AND present=1 AND legacy=0""", (hardware,)).fetchone()
    if row and row["kind"] == "screen":
        observer = db.execute("SELECT 1 FROM screen_receipt WHERE slot=1 AND available=1 AND session=?",
                              (request.get("screen_session"),)).fetchone()
    else:
        observer = db.execute("SELECT 1 FROM device_observer WHERE slot=1 AND available=1 AND session=?",
                              (request.get("session"),)).fetchone()
    if not row or not observer:
        raise ValueError("Device is no longer available to add")
    if request.get("device"):
        owner = reviewed_device(db, request["device"], request["membership"])
        # The hardware gets an entry of its own behind the saved one, so the two can be separated again.
        own = create_entity(db, row["name"], chosen_kind({"kind": owner["kind"]}, row["kind"]))
        db.execute("UPDATE device_hardware SET device=?,original_device=? WHERE id=?", (owner["id"], own, hardware))
        carry_dpi(db, owner["id"])
        return owner["id"]
    identifier = create_entity(db, request["name"], chosen_kind(request, row["kind"]))
    db.execute("UPDATE device_hardware SET device=?,original_device=? WHERE id=?", (identifier, identifier, hardware))
    return identifier


def carry_dpi(db, device):
    """The same mouse under another identity keeps its DPI, as long as its name stands for one setting."""
    db.execute("""INSERT INTO pointing_dpi(hardware,dpi) SELECT m.id,MIN(p.dpi) FROM device_hardware m
        JOIN device_hardware same ON same.device=m.device AND same.name=m.name JOIN pointing_dpi p ON p.hardware=same.id
        WHERE m.device=? AND m.id NOT IN (SELECT hardware FROM pointing_dpi) GROUP BY m.id HAVING COUNT(DISTINCT p.dpi)=1""", (device,))


def merge_devices(db, request):
    members = request["members"]
    if not isinstance(members, list) or not 2 <= len(members) <= 64:
        raise ValueError("Choose at least two devices")
    devices = [reviewed_device(db, item["id"], item["membership"]) for item in members]
    primary = devices[0]
    if len({row["id"] for row in devices}) != len(devices) or any(row["kind"] != primary["kind"] for row in devices):
        raise ValueError("Choose different devices of the same type")
    db.execute("UPDATE device_entities SET name=? WHERE id=?", (name(request["name"], device_name="device"), primary["id"]))
    db.executemany("UPDATE device_hardware SET device=? WHERE device=?", ((primary["id"], row["id"]) for row in devices[1:]))
    carry_dpi(db, primary["id"])
    return primary["id"]


def separate_device(db, device, request):
    hardware = opaque(request["hardware"])
    row = db.execute("SELECT * FROM device_hardware WHERE id=? AND device=?", (hardware, device["id"])).fetchone()
    if not row or request["membership"].count(",") == 0:
        raise ValueError("Choose a linked identity to separate")
    label = name(request["name"], device_name="device")
    target = row["original_device"]
    remaining = device["id"]
    if target == remaining:
        # As with Wellbeing apps, move the remaining group so the original UUID can leave intact.
        remaining = create_entity(db, device["name"], device["kind"])
        db.execute("UPDATE device_hardware SET device=? WHERE device=? AND id<>?",
                   (remaining, device["id"], hardware))
    elif membership(db, target):
        target = create_entity(db, label, device["kind"])
    db.execute("UPDATE device_entities SET name=?,kind=? WHERE id=?", (label, device["kind"], target))
    db.execute("UPDATE device_hardware SET device=?,original_device=? WHERE id=?", (target, target, hardware))
    return remaining


def delete_device_history(db, device_id):
    # The source tables own counters through cascading foreign keys.
    for scope in ("keyboard", "pointing"):
        sources = """SELECT h.source FROM device_history h
            JOIN device_hardware m ON m.id=h.hardware WHERE h.scope=? AND m.device=?"""
        groups = db.execute(f"""SELECT DISTINCT group_id FROM {scope}_sources
            WHERE id IN ({sources}) AND group_id IS NOT NULL""", (scope, device_id)).fetchall()
        db.execute(f"DELETE FROM {scope}_sources WHERE id IN ({sources})", (scope, device_id))
        for (group_id,) in groups:
            remaining = db.execute(f"SELECT COUNT(*) FROM {scope}_sources WHERE group_id=?", (group_id,)).fetchone()[0]
            if remaining < 2:
                db.execute(f"UPDATE {scope}_sources SET group_id=NULL WHERE group_id=?", (group_id,))
                db.execute(f"DELETE FROM {scope}_groups WHERE id=?", (group_id,))
        db.execute(f"DELETE FROM device_evidence WHERE scope=? AND source IN ({sources})",
                   (scope, scope, device_id))
    db.execute("""DELETE FROM device_legacy_sources WHERE source IN (
        SELECT h.source FROM device_history h JOIN device_hardware m ON m.id=h.hardware
        WHERE h.scope='keyboard' AND m.device=?)""", (device_id,))
    db.execute("""DELETE FROM device_history WHERE hardware IN
        (SELECT id FROM device_hardware WHERE device=?) AND reader=0""", (device_id,))
    db.execute("DELETE FROM device_evidence WHERE hardware IN (SELECT id FROM device_hardware WHERE device=?)",
               (device_id,))
    db.execute("DELETE FROM pointing_dpi WHERE hardware IN (SELECT id FROM device_hardware WHERE device=?)", (device_id,))
    db.execute("DELETE FROM screen_sources WHERE id IN (SELECT id FROM device_hardware WHERE device=? AND kind='screen')", (device_id,))
    # Retain current detections so connected hardware can be added again with zero activity.
    db.execute("UPDATE device_hardware SET device=NULL,original_device=NULL,last_seen=NULL WHERE device=?",
               (device_id,))
    db.execute("""DELETE FROM device_entities WHERE NOT EXISTS
        (SELECT 1 FROM device_hardware WHERE device=device_entities.id OR original_device=device_entities.id)
        AND NOT EXISTS (SELECT 1 FROM device_links WHERE device=device_entities.id)""")


def manage(db, request):
    operation = request["operation"]
    with db:
        db.execute("BEGIN IMMEDIATE")
        if operation == "device_add":
            identifier = add_device(db, request)
        elif operation == "device_merge":
            identifier = merge_devices(db, request)
        else:
            device = reviewed_device(db, request["device"], request["membership"])
            identifier = device["id"]
            if operation == "device_update":
                db.execute("UPDATE device_entities SET name=?,kind=? WHERE id=?",
                           (name(request["name"], device_name="device"), chosen_kind(request, device["kind"]), identifier))
            elif operation == "device_separate":
                identifier = separate_device(db, device, request)
            elif operation == "device_delete":
                if request.get("confirm") is not True:
                    raise ValueError("Deleting a saved device requires explicit confirmation")
                # A pointing device can still own keyboard history from an earlier selection.
                if db.execute("""SELECT 1 FROM device_history h JOIN device_hardware m ON m.id=h.hardware
                    WHERE m.device=? AND h.scope='keyboard'""", (identifier,)).fetchone():
                    db.execute("DELETE FROM keyboard_receipt")
                delete_device_history(db, identifier)
                identifier = ""
            else:
                raise ValueError("Unknown device action")
    return {"selection": identifier, "approved": approved(db), "approved_pointers": approved_pointers(db)}
