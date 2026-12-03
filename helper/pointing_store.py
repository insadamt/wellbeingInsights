"""Persist the Rust collector's pointing identities in the shared archive and reuse device management."""

from contextlib import nullcontext

from device_store import integer, manage as manage_devices, name, opaque

TABLES = ("pointing_groups", "pointing_sources")
SCHEMA = (
    "CREATE TABLE pointing_groups(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)",
    """CREATE TABLE pointing_sources(id TEXT PRIMARY KEY, name TEXT NOT NULL,
        kind TEXT NOT NULL CHECK(kind IN ('mouse', 'touchpad')), alias TEXT NOT NULL DEFAULT '',
        group_id INTEGER REFERENCES pointing_groups(id)) WITHOUT ROWID""",
)


def device_kind(value):
    if value not in ("mouse", "touchpad"):
        raise ValueError("Invalid pointing device type")
    return value


def device_name(value, optional=False):
    return name(value, optional=optional, device_name="pointing device")


def record(db, devices, *, transactional=True):
    if isinstance(devices, dict):
        devices = devices["devices"]
    if not isinstance(devices, list):
        raise ValueError("Invalid pointing device inventory")
    changed = False
    with db if transactional else nullcontext():
        for entry in devices:
            identifier, kind = opaque(entry["id"]), device_kind(entry["kind"])
            # Drop device-supplied format characters that are unsuitable for an archive label.
            label = "".join(char for char in entry["name"] if char.isprintable()).strip()
            display = device_name(label or ("Mouse" if kind == "mouse" else "Touchpad"))
            changed |= bool(db.execute("""INSERT INTO pointing_sources(id,kind,name) VALUES(?,?,?)
                ON CONFLICT(id) DO UPDATE SET name=excluded.name
                WHERE pointing_sources.kind=excluded.kind AND pointing_sources.name<>excluded.name""",
                (identifier, kind, display)).rowcount)
    return {"changed": changed}


def catalog(db, request):
    devices, groups = [], {}
    rows = db.execute("""SELECT pointing_sources.id, kind, COALESCE(NULLIF(alias,''),pointing_sources.name) label,
        group_id, pointing_groups.name group_name
        FROM pointing_sources LEFT JOIN pointing_groups ON group_id=pointing_groups.id
        ORDER BY label COLLATE NOCASE, pointing_sources.id""")
    for row in rows:
        source = {"id": row["id"], "name": row["label"], "group": row["group_id"], "kind": row["kind"]}
        devices.append(source)
        if row["group_id"] is not None:
            identifier = f"group:{row['group_id']}"
            group = groups.setdefault(identifier, {"id": identifier, "name": row["group_name"], "members": []})
            group["members"].append(source["id"])
    return {"devices": list(groups.values()) + devices, "request_token": request.get("request_token")}


def manage(db, request):
    return manage_devices(db, request, "pointing")


def backup_data(db):
    return {
        "groups": [list(row) for row in db.execute("SELECT id,name FROM pointing_groups ORDER BY id")],
        "sources": [list(row) for row in db.execute("SELECT id,name,kind,alias,group_id FROM pointing_sources ORDER BY id")],
    }


def restore_backup(db, data):
    if not isinstance(data, dict) or set(data) != {"groups", "sources"} or any(not isinstance(rows, list) for rows in data.values()):
        raise ValueError("Invalid pointing device backup")
    db.executemany("INSERT INTO pointing_groups VALUES(?,?)",
                   ((integer(group, 1, 2**53 - 1), device_name(label)) for group, label in data["groups"]))
    db.executemany("INSERT INTO pointing_sources VALUES(?,?,?,?,?)",
                   ((opaque(source), device_name(label), device_kind(kind), device_name(alias, optional=True),
                     None if group is None else integer(group, 1, 2**53 - 1))
                    for source, label, kind, alias, group in data["sources"]))
    if db.execute("""SELECT 1 FROM pointing_groups LEFT JOIN pointing_sources ON group_id=pointing_groups.id
        GROUP BY pointing_groups.id HAVING COUNT(pointing_sources.id)<2""").fetchone():
        raise ValueError("Invalid pointing device group")
