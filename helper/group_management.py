"""Edit merged identities and separate individual sources; depends on catalog, icons and SQLite."""
import json
import uuid

from catalog import app_info, invalidate_identities, membership_signature, resolve_id
from icons import copy_icon, icon_url


def group_members(db, identity):
    rows = db.execute("SELECT raw_id,name,icon FROM sources WHERE identity_id=? ORDER BY raw_id", (identity,))
    return [{"id": row["raw_id"], "name": row["name"] or row["raw_id"],
             "icon_hash": row["icon"], "icon": icon_url(db, row["icon"]),
             "source_ids": [row["raw_id"]]} for row in rows]


def checked_group(db, payload):
    identity = resolve_id(db, payload.get("group_id", ""))
    members = group_members(db, identity)
    if len(members) < 2 or payload.get("membership_signature") != membership_signature(db, [identity]):
        raise ValueError("App group changed. Review it again.")
    return identity, members


def update_group(db, payload):
    identity, members = checked_group(db, payload)
    name = payload.get("name", "")
    if not isinstance(name, str) or not name.strip() or len(name.strip()) > 512:
        raise ValueError("Enter a group name of up to 512 characters")
    icon = payload.get("icon_hash", "")
    current_icon = app_info(db, identity)["icon_hash"]
    if payload.get("icon_path"):
        icon = copy_icon(db, payload["icon_path"])
        if not icon:
            raise ValueError("Choose a valid image no larger than 1 MiB")
    elif icon not in {current_icon, *(member["icon_hash"] for member in members)}:
        raise ValueError("Choose an icon from this group")
    with db:
        db.execute("UPDATE identities SET name=?,icon=? WHERE id=?", (name.strip(), icon, identity))
    return {"app": app_info(db, identity)}


def remove_group_member(db, payload):
    if payload.get("confirm") is not True:
        raise ValueError("Separating an app requires confirmation")
    identity, members = checked_group(db, payload)
    raw_id = payload.get("source_id")
    source = db.execute("SELECT * FROM sources WHERE raw_id=? AND identity_id=?", (raw_id, identity)).fetchone()
    if not source:
        raise ValueError("App is no longer in this group")
    group = app_info(db, identity)
    affected = {member["id"] for member in members}
    with db:
        invalidate_identities(db, [identity])
        if source["original_id"] == identity:
            replacement = "group_" + uuid.uuid4().hex
            db.execute("INSERT INTO identities(id,name,icon) VALUES (?,?,?)", (replacement, group["name"], group["icon_hash"]))
            db.execute("UPDATE sources SET identity_id=? WHERE identity_id=? AND raw_id<>?", (replacement, identity, raw_id))
        db.execute("UPDATE sources SET identity_id=original_id WHERE raw_id=?", (raw_id,))
        db.execute("UPDATE identities SET name=?,icon=? WHERE id=?", (source["name"] or raw_id, source["icon"], source["original_id"]))
        # Old whole-group reversals cannot safely replay after a partial split.
        for merge in db.execute("SELECT seq,before_state FROM merges WHERE undone=0").fetchall():
            saved = json.loads(merge["before_state"])
            if affected.intersection(row["raw_id"] for row in saved["sources"]):
                db.execute("UPDATE merges SET undone=1 WHERE seq=?", (merge["seq"],))
    return {"removed": raw_id}
