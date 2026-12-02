"""Persist user-defined devices and immutable source assignments in the shared SQLite archive."""

import uuid

from device_store import name, opaque

TABLES = ("device_entities", "device_links", "device_connections", "device_interfaces", "device_legacy_sources", "device_observer")
SCHEMA = (
    """CREATE TABLE device_entities(id TEXT PRIMARY KEY, name TEXT NOT NULL,
       kind TEXT NOT NULL CHECK(kind IN ('keyboard','mouse','touchpad')))""",
    """CREATE TABLE device_links(scope TEXT NOT NULL CHECK(scope IN ('keyboard','pointing')),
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
    if value not in ("keyboard", "mouse", "touchpad"):
        raise ValueError("Choose Keyboard, Mouse, or Touchpad")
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


def approved(db):
    return [row[0] for row in db.execute("""SELECT source FROM device_links JOIN device_entities
        ON device=id WHERE scope='keyboard' AND kind='keyboard' ORDER BY source""")]


def require_entity(db, identifier):
    identifier = opaque(identifier)
    row = db.execute("SELECT * FROM device_entities WHERE id=?", (identifier,)).fetchone()
    if row is None:
        raise ValueError("Device no longer available")
    return row


def selected_sources(db, request):
    sources = request.get("sources")
    if not isinstance(sources, list) or not sources or len(sources) > 256:
        raise ValueError("Select at least one interface")
    selected = set()
    for item in sources:
        scope, source = item["scope"], opaque(item["source"])
        if scope not in ("keyboard", "pointing") or (scope, source) in selected:
            raise ValueError("Invalid interface selection")
        if not db.execute("SELECT 1 FROM device_interfaces WHERE scope=? AND source=?", (scope, source)).fetchone():
            raise ValueError("The detected interface selection changed")
        selected.add((scope, source))
    return selected


def set_connection_mode(db, request, selected):
    mode = request.get("connection_mode", "")
    if mode not in ("", "usb", "dongle"):
        raise ValueError("Choose USB or wireless dongle")
    if not mode:
        return
    for scope, source in selected:
        rows = db.execute("""SELECT c.id,c.transport FROM device_connections c JOIN device_interfaces i
            ON i.connection=c.id WHERE scope=? AND source=?""", (scope, source)).fetchall()
        for row in rows:
            if row["transport"] != "usb":
                raise ValueError("Only USB connections can be marked as a dongle")
            db.execute("UPDATE device_connections SET user_transport=? WHERE id=?", (mode, row["id"]))


def verify_new_connection(db, connection, selected):
    connection = opaque(connection)
    sources = db.execute("""SELECT i.scope,i.source FROM device_interfaces i
        JOIN device_connections c ON c.id=i.connection
        LEFT JOIN device_links l ON l.scope=i.scope AND l.source=i.source
        WHERE c.id=? AND c.present=1 AND l.device IS NULL""", (connection,))
    # A stale Add draft must never move a source that another action already saved.
    if selected != {(row["scope"], row["source"]) for row in sources}:
        raise ValueError("Device changed. Go back and select it again.")


def update_connection_mode(db, device, connection, mode):
    if mode not in ("", "usb", "dongle"):
        raise ValueError("Choose a connection type")
    updated = db.execute("""UPDATE device_connections SET user_transport=?
        WHERE id=? AND transport='usb' AND EXISTS (
            SELECT 1 FROM device_interfaces i JOIN device_links l USING(scope,source)
            WHERE i.connection=device_connections.id AND l.device=?)""", (mode, opaque(connection), device))
    if not updated.rowcount:
        raise ValueError("USB connection no longer belongs to this device")


def manage(db, request):
    operation = request["operation"]
    with db:
        db.execute("BEGIN IMMEDIATE")
        if operation in ("device_add", "device_assign"):
            selected = selected_sources(db, request)
            if operation == "device_add" and "connection" in request:
                verify_new_connection(db, request["connection"], selected)
            set_connection_mode(db, request, selected)
            identifier = (create_entity(db, request["name"], request["kind"]) if operation == "device_add"
                          else require_entity(db, request["device"])["id"])
            for scope, source in selected:
                db.execute("""INSERT INTO device_links VALUES(?,?,?) ON CONFLICT(scope,source)
                    DO UPDATE SET device=excluded.device""", (scope, source, identifier))
        elif operation == "device_update":
            identifier = require_entity(db, request["device"])["id"]
            if "connection" in request:
                update_connection_mode(db, identifier, request["connection"], request["connection_mode"])
            else:
                db.execute("UPDATE device_entities SET name=?,kind=? WHERE id=?",
                           (name(request["name"], device_name="device"), kind(request["kind"]), identifier))
        elif operation == "device_merge":
            members = request["members"]
            if not isinstance(members, list) or len(set(members)) != len(members) or len(members) < 2:
                raise ValueError("Choose at least two devices")
            primary = require_entity(db, members[0])
            identifier = primary["id"]
            merged_kind = kind(request.get("kind", primary["kind"]))
            db.execute("UPDATE device_entities SET name=?,kind=? WHERE id=?",
                       (name(request["name"], device_name="device"), merged_kind, identifier))
            for member in members[1:]:
                require_entity(db, member)
                db.execute("UPDATE device_links SET device=? WHERE device=?", (identifier, member))
                db.execute("DELETE FROM device_entities WHERE id=?", (member,))
        elif operation == "device_separate":
            previous = require_entity(db, request["device"])
            selected = selected_sources(db, request)
            for scope, source in selected:
                row = db.execute("SELECT device FROM device_links WHERE scope=? AND source=?", (scope, source)).fetchone()
                if row is None or row["device"] != previous["id"]:
                    raise ValueError("The device assignment changed")
            identifier = create_entity(db, request["name"], request.get("kind", previous["kind"]))
            for scope, source in selected:
                db.execute("UPDATE device_links SET device=? WHERE scope=? AND source=?", (identifier, scope, source))
        else:
            raise ValueError("Unknown device action")
        db.execute("DELETE FROM device_entities WHERE id NOT IN (SELECT device FROM device_links)")
    return {"selection": identifier, "approved": approved(db)}
