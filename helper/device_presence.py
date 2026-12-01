"""Record observed UTC connection transitions and build the shared device setup catalog."""

import datetime as dt

from device_registry import approved, kind
from device_store import integer, name, opaque


def timestamp(value):
    parsed = dt.datetime.fromisoformat(value)
    if parsed.tzinfo is None:
        raise ValueError("Connection observations require a time zone")
    return parsed.astimezone(dt.timezone.utc).isoformat()


def observe(db, request):
    session = opaque(request["session"])
    sequence = integer(request["sequence"], 1, 2**53 - 1)
    now = timestamp(request["observed_at"])
    available = request["connections"] is not None
    with db:
        db.execute("BEGIN IMMEDIATE")
        previous = db.execute("SELECT * FROM device_observer WHERE slot=1").fetchone()
        if previous and previous["session"] == session and sequence <= previous["sequence"]:
            return {"approved": approved(db), "changed": False}
        continuous = bool(previous and previous["session"] == session and previous["available"])
        if previous and previous["session"] == session and now < previous["observed_at"]:
            # Sequence order remains reliable if the wall clock is corrected during a lease.
            now = previous["observed_at"]
        if available:
            connections = request["connections"]
            if not isinstance(connections, list) or len(connections) > 256:
                raise ValueError("Invalid device inventory")
            present = set()
            legacy_claims = set()
            for connection in connections:
                identifier = opaque(connection["id"])
                if identifier in present:
                    raise ValueError("Duplicate connection")
                present.add(identifier)
                prior = db.execute("SELECT * FROM device_connections WHERE id=?", (identifier,)).fetchone()
                still_present = continuous and prior is not None and prior["present"]
                since = prior["detected_since"] if still_present else now
                uncertain = prior["uncertain"] if still_present else int(not continuous)
                last_connected = prior["last_connected"] if prior and (still_present or not continuous) else now
                transport = connection["transport"]
                if transport not in ("usb", "bluetooth", "internal"):
                    raise ValueError("Invalid transport")
                db.execute("""INSERT INTO device_connections(id,name,transport,parent,present,detected_since,last_connected,last_seen,uncertain)
                    VALUES(?,?,?,?,1,?,?,?,?)
                    ON CONFLICT(id) DO UPDATE SET name=excluded.name, transport=excluded.transport,
                    parent=excluded.parent,present=1,detected_since=excluded.detected_since,
                    last_connected=excluded.last_connected,last_seen=excluded.last_seen,uncertain=excluded.uncertain""",
                    (identifier, name(connection["name"], device_name="connection"), transport,
                     opaque(connection["parent"]), since, last_connected, now, uncertain))
                interfaces = connection["interfaces"]
                if not isinstance(interfaces, list) or len(interfaces) > 256:
                    raise ValueError("Invalid interface inventory")
                for interface in interfaces:
                    scope = interface["scope"]
                    if scope not in ("keyboard", "pointing"):
                        raise ValueError("Invalid interface scope")
                    legacy = interface.get("legacy_source")
                    if legacy and scope == "keyboard" and db.execute(
                            "SELECT 1 FROM device_legacy_sources WHERE source=? AND claimed=0", (opaque(legacy),)).fetchone():
                        row = db.execute("SELECT device FROM device_links WHERE scope='keyboard' AND source=?", (opaque(legacy),)).fetchone()
                        if row:
                            legacy_claims.add(legacy)
                            db.execute("INSERT OR IGNORE INTO device_links VALUES('keyboard',?,?)", (opaque(interface["source"]), row["device"]))
                    db.execute("""INSERT INTO device_interfaces VALUES(?,?,?,?,?)
                        ON CONFLICT(connection,scope,source) DO UPDATE SET name=excluded.name,kind=excluded.kind""",
                        (identifier, scope, opaque(interface["source"]),
                         name(interface["name"], device_name="interface"), kind(interface["kind"])))
            db.executemany("UPDATE device_legacy_sources SET claimed=1 WHERE source=?", ((source,) for source in legacy_claims))
            for row in db.execute("SELECT id FROM device_connections WHERE present=1").fetchall():
                if row["id"] not in present:
                    db.execute("UPDATE device_connections SET present=0 WHERE id=?", (row["id"],))
        db.execute("""INSERT INTO device_observer VALUES(1,?,?,?,?) ON CONFLICT(slot)
            DO UPDATE SET session=excluded.session,sequence=excluded.sequence,
            observed_at=excluded.observed_at,available=excluded.available""", (session, sequence, now, int(available)))
    return {"approved": approved(db), "changed": True}


def catalog(db, request):
    devices = [dict(row) for row in db.execute("SELECT * FROM device_entities ORDER BY name COLLATE NOCASE,id")]
    assignments = {(row["scope"], row["source"]): row["device"] for row in db.execute("SELECT * FROM device_links")}
    observer = db.execute("SELECT * FROM device_observer WHERE slot=1").fetchone()
    available = bool(observer and observer["available"] and observer["session"] == request.get("session"))
    connections = []
    for row in db.execute("SELECT * FROM device_connections ORDER BY name COLLATE NOCASE,id"):
        connection = dict(row)
        connection["transport"] = row["user_transport"] or row["transport"]
        connection["status"] = ("connected" if row["present"] else "disconnected") if available else "unavailable"
        connection["interfaces"] = []
        for interface in db.execute("SELECT * FROM device_interfaces WHERE connection=? ORDER BY scope,source", (row["id"],)):
            item = dict(interface)
            item["device"] = assignments.get((item["scope"], item["source"]), "")
            connection["interfaces"].append(item)
        connection["suggested_kind"] = next((item["kind"] for item in connection["interfaces"] if item["kind"] == "touchpad"),
            "mouse" if any(item["kind"] == "mouse" for item in connection["interfaces"]) else "keyboard")
        connections.append(connection)
    for device in devices:
        device["connections"] = [dict(connection, interfaces=[item for item in connection["interfaces"]
            if item["device"] == device["id"]]) for connection in connections
            if any(item["device"] == device["id"] for item in connection["interfaces"])]
        statuses = [item["status"] for item in device["connections"]]
        device["status"] = "connected" if "connected" in statuses else "disconnected" if available and statuses else "unavailable"
        device["suggestions"] = []
    # Similar names are hints only. The caller must explicitly choose every assignment.
    for connection in connections:
        tokens = set(connection["name"].lower().split()) - {"keyboard", "mouse", "control", "usb", "device"}
        connection["suggestions"] = [device["id"] for device in devices
            if tokens.intersection(device["name"].lower().split())]
    return {"devices": devices, "connections": connections, "approved": approved(db),
            "request_token": request.get("request_token")}
