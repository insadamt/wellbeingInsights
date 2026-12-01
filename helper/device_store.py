"""Validate device names and IDs and apply reversible membership in the shared SQLite archive."""

import re

OPAQUE_ID = re.compile("[a-f0-9]{32,64}")


def opaque(value):
    if not isinstance(value, str) or not OPAQUE_ID.fullmatch(value):
        raise ValueError("Invalid device identity")
    return value


def name(value, optional=False, device_name="keyboard"):
    if not isinstance(value, str):
        raise ValueError(f"Enter a {device_name} name")
    value = value.strip()
    if len(value) > 120 or (not optional and not value) or any(not char.isprintable() for char in value):
        raise ValueError(f"Enter a {device_name} name of up to 120 printable characters")
    return value


def integer(value, low, high):
    if type(value) is not int or not low <= value <= high:
        raise ValueError("Invalid device counter or identifier")
    return value


def manage(db, request, scope):
    operation = request["operation"].removeprefix(f"{scope}_")
    sources = f"{scope}_sources"
    groups = f"{scope}_groups"
    device_name = "keyboard" if scope == "keyboard" else "pointing device"
    with db:
        db.execute("BEGIN IMMEDIATE")
        if operation == "merge":
            members = request["members"]
            if not isinstance(members, list) or not 2 <= len(members) <= 64 or len(set(members)) != len(members):
                raise ValueError(f"Choose at least two separate {device_name}s")
            for member in members:
                row = db.execute(f"SELECT group_id FROM {sources} WHERE id=?", (opaque(member),)).fetchone()
                if row is None or row["group_id"] is not None:
                    raise ValueError(f"The {device_name} selection changed")
            group = db.execute(f"INSERT INTO {groups}(name) VALUES(?)", (name(request["name"], device_name=device_name),)).lastrowid
            db.executemany(f"UPDATE {sources} SET group_id=? WHERE id=?", ((group, member) for member in members))
            return {"selection": "group:" + str(group)}
        target = request["device"]
        if target.startswith("group:"):
            group = integer(int(target.removeprefix("group:")), 1, 2**53 - 1)
            if operation == "unmerge":
                db.execute(f"UPDATE {sources} SET group_id=NULL WHERE group_id=?", (group,))
                changed = db.execute(f"DELETE FROM {groups} WHERE id=?", (group,))
            else:
                changed = db.execute(f"UPDATE {groups} SET name=? WHERE id=?", (name(request["name"], device_name=device_name), group))
        elif operation == "rename":
            changed = db.execute(f"UPDATE {sources} SET alias=? WHERE id=?",
                                 (name(request["name"], optional=True, device_name=device_name), opaque(target)))
        else:
            raise ValueError(f"Choose a merged {device_name}")
        if changed.rowcount != 1:
            raise ValueError(f"The {device_name} is no longer available")
    return {"selection": "" if operation == "unmerge" else target}
