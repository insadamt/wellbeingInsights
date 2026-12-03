"""Reconcile collector observations with saved hardware and expose a device-level catalog."""

import datetime as dt
import json

from device_registry import approved, approved_pointers, kind
from device_store import integer, name, opaque

TRANSPORTS = ("usb", "bluetooth", "unknown")


def timestamp(value):
    parsed = dt.datetime.fromisoformat(value)
    if parsed.tzinfo is None:
        raise ValueError("Connection observations require a time zone")
    return parsed.astimezone(dt.timezone.utc).isoformat()


def identities(values):
    if not isinstance(values, list) or len(values) > 256:
        raise ValueError("Invalid hardware evidence")
    return {opaque(value) for value in values}


# ============================================================
# Collector reconciliation
# ============================================================


def record_observations(db, connections, now):
    if not isinstance(connections, list) or len(connections) > 256:
        raise ValueError("Invalid device inventory")
    present, reader_map, pointer_map = set(), {}, {}
    for connection in connections:
        identifier = opaque(connection["id"])
        if identifier in present or connection["transport"] not in TRANSPORTS:
            raise ValueError("Invalid hardware identity")
        present.add(identifier)
        device_kind = kind(connection["kind"])
        label = name(connection["name"], device_name="device")
        db.execute("""INSERT INTO device_hardware(id,name,kind,transport,present,last_seen)
                    VALUES(?,?,?,?,1,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,
                    kind=excluded.kind,present=1,
                    last_seen=MAX(COALESCE(device_hardware.last_seen,excluded.last_seen),excluded.last_seen)
                    """, (identifier, label, device_kind, connection["transport"], now))
        if device_kind == "screen":
            raise ValueError("Unexpected display in physical device inventory")
        keyboard = device_kind == "keyboard"
        readers = identities(connection["sources"])
        if not keyboard and readers:
            raise ValueError("Unexpected keyboard reader")
        alternate = connection.get("alternate_keyboard", {})
        if not keyboard:
            readers = identities(alternate.get("sources", []))
        if reader_map.keys() & readers:
            raise ValueError("A reader cannot belong to multiple devices")
        reader_map.update(dict.fromkeys(readers, identifier))
        pointers = identities(connection.get("pointing_sources", []))
        if pointer_map.keys() & pointers:
            raise ValueError("A pointer reader cannot belong to multiple devices")
        pointer_map.update(dict.fromkeys(pointers, identifier))
        scoped_evidence = {
            "keyboard": readers | identities(connection["previous"] if keyboard else alternate.get("previous", [])),
            "pointing": identities(connection.get("pointing_previous", []) if keyboard else connection["previous"]),
        }
        for scope, previous in scoped_evidence.items():
            db.executemany("""INSERT OR IGNORE INTO device_evidence(scope,source,hardware)
                SELECT ?,?,? WHERE EXISTS (SELECT 1 FROM device_history h JOIN device_hardware m ON m.id=h.hardware
                WHERE h.scope=? AND h.source=? AND m.legacy=1)""",
                ((scope, source, identifier, scope, source) for source in previous))
    for identifier in present:
        reconcile_history(db, identifier)
    for source, identifier in reader_map.items():
        # Built-in readers can still use an exact legacy counter key while ownership is unresolved.
        db.execute("""INSERT INTO device_history(scope,source,hardware,reader) VALUES('keyboard',?,?,1)
            ON CONFLICT(scope,source) DO UPDATE SET reader=1 WHERE hardware=excluded.hardware OR EXISTS
            (SELECT 1 FROM device_hardware WHERE id=device_history.hardware AND legacy=1 AND kind='keyboard')""",
            (source, identifier))
    for row in db.execute("SELECT source FROM device_history WHERE scope='keyboard' AND reader=1").fetchall():
        if row["source"] not in reader_map:
            db.execute("UPDATE device_history SET reader=0 WHERE scope='keyboard' AND source=?", (row["source"],))
    for source, identifier in pointer_map.items():
        db.execute("""INSERT INTO device_history(scope,source,hardware,reader) VALUES('pointing',?,?,1)
            ON CONFLICT(scope,source) DO UPDATE SET reader=1 WHERE hardware=excluded.hardware""",
            (source, identifier))
    for row in db.execute("SELECT source FROM device_history WHERE scope='pointing' AND reader=1").fetchall():
        if row["source"] not in pointer_map:
            db.execute("UPDATE device_history SET reader=0 WHERE scope='pointing' AND source=?", (row["source"],))
    for row in db.execute("SELECT id FROM device_hardware WHERE present=1 AND kind<>'screen'").fetchall():
        if row["id"] not in present:
            db.execute("UPDATE device_hardware SET present=0 WHERE id=?", (row["id"],))


def reconcile_history(db, identifier):
    hardware = db.execute("SELECT * FROM device_hardware WHERE id=?", (identifier,)).fetchone()
    candidates = db.execute("""SELECT h.scope,h.source,m.device,
        (SELECT COUNT(*) FROM device_evidence others WHERE others.scope=h.scope AND others.source=h.source) matches
        FROM device_evidence d JOIN device_history h USING(scope,source)
        JOIN device_hardware m ON m.id=h.hardware
        WHERE d.hardware=? AND m.legacy=1""", (identifier,)).fetchall()
    owners = {row["device"] for row in candidates}
    if len(owners) != 1 or any(row["matches"] != 1 for row in candidates):
        return
    owner = owners.pop()
    if hardware["device"] not in (None, owner):
        return
    if hardware["device"] is None:
        db.execute("UPDATE device_hardware SET device=?,original_device=? WHERE id=?", (owner, owner, identifier))
    for row in candidates:
        db.execute("UPDATE device_history SET hardware=? WHERE scope=? AND source=?", (identifier, row["scope"], row["source"]))
        db.execute("DELETE FROM device_evidence WHERE scope=? AND source=?", (row["scope"], row["source"]))
    db.execute("DELETE FROM device_hardware WHERE legacy=1 AND NOT EXISTS (SELECT 1 FROM device_history WHERE hardware=id)")


def observe(db, request):
    session = opaque(request["session"])
    sequence = integer(request["sequence"], 1, 2**53 - 1)
    now = timestamp(request["observed_at"])
    available = request["connections"] is not None
    with db:
        db.execute("BEGIN IMMEDIATE")
        previous = db.execute("SELECT * FROM device_observer WHERE slot=1").fetchone()
        if previous and previous["session"] == session and sequence <= previous["sequence"]:
            return {"approved": approved(db), "approved_pointers": approved_pointers(db), "changed": False}
        if available:
            record_observations(db, request["connections"], now)
        db.execute("""INSERT INTO device_observer VALUES(1,?,?,?,?) ON CONFLICT(slot)
            DO UPDATE SET session=excluded.session,sequence=excluded.sequence,
            observed_at=excluded.observed_at,available=excluded.available""", (session, sequence, now, int(available)))
    return {"approved": approved(db), "approved_pointers": approved_pointers(db), "changed": True}


# ============================================================
# Device catalog
# ============================================================


def observations_available(db, session):
    observer = db.execute("SELECT * FROM device_observer WHERE slot=1").fetchone()
    return bool(observer and observer["available"] and observer["session"] == session)


def status_for(present, legacy, available):
    if legacy or not available:
        return "unavailable"
    return "connected" if present else "disconnected"


def catalog(db, request):
    available = observations_available(db, request.get("session"))
    screen_available = bool(db.execute("SELECT 1 FROM screen_receipt WHERE available=1 AND session=?",
                                       (request.get("screen_session"),)).fetchone())
    saved, detections = {}, []
    for row in db.execute("""SELECT h.*,e.name friendly,e.kind selected_kind,s.metadata screen_metadata FROM device_hardware h
        LEFT JOIN device_entities e ON e.id=h.device LEFT JOIN screen_sources s ON s.id=h.id ORDER BY h.id"""):
        status = status_for(row["present"], row["legacy"], screen_available if row["kind"] == "screen" else available)
        identity = {"id": row["id"], "name": row["name"], "kind": row["kind"], "transport": row["transport"],
                    "status": status, "last_seen": row["last_seen"]}
        if row["screen_metadata"]:
            identity["connector"] = json.loads(row["screen_metadata"])["connector"]
        if row["device"]:
            device = saved.setdefault(row["device"], {"id": row["device"], "name": row["friendly"],
                                       "kind": row["selected_kind"], "identities": []})
            device["identities"].append(identity)
        elif status == "connected":
            detections.append(identity)
    for device in saved.values():
        device["membership"] = ",".join(item["id"] for item in device["identities"])
    def order(item):
        return item["name"].casefold(), item["id"]
    return {"devices": sorted(saved.values(), key=order), "detections": sorted(detections, key=order),
            "request_token": request.get("request_token")}
