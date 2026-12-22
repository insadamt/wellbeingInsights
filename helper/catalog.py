"""Permanent identities and reversible, explicitly approved grouping; depends on schema, icons and SQLite."""
import datetime as dt
import hashlib
from itertools import combinations
import json
import re

from icons import copy_icon, icon_url
from schema import ensure_source
from app_search import search_filter


def resolve_id(db, identifier):
    row = db.execute("SELECT identity_id FROM sources WHERE raw_id=? OR original_id=? ORDER BY raw_id LIMIT 1", (identifier, identifier)).fetchone()
    return row[0] if row else identifier


def app_info(db, identifier):
    identity = resolve_id(db, identifier)
    row = db.execute("SELECT * FROM identities WHERE id=?", (identity,)).fetchone()
    sources = [dict(item) for item in db.execute("SELECT raw_id,name,desktop_id,component_id,source,edition,icon FROM sources WHERE identity_id=? ORDER BY CASE WHEN original_id=identity_id THEN 0 ELSE 1 END,raw_id", (identity,))]
    for source in sources:
        source["icon_url"] = icon_url(db, source["icon"])
    name = row["name"] if row else identifier
    raw_ids = [source["raw_id"] for source in sources]
    return {"id": raw_ids[0] if len(raw_ids) == 1 else identity, "canonical_id": identity,
            "name": name, "icon": icon_url(db, row["icon"]) if row else "",
            "icon_hash": row["icon"] if row else "", "source_ids": raw_ids, "sources": sources}


CATALOG_ORDERS = {"name": "readable(i.name),i.id", "time": "COALESCE(u.seconds,0) DESC,readable(i.name),i.id",
                  "recent": "COALESCE(u.last_used,'') DESC,readable(i.name),i.id"}
WEB_APP = re.compile(r"(?:chrome|chromium|brave|msedge|vivaldi|helium)-(?:www\.)?([^_]+)__(.*)-[^-]+", re.IGNORECASE)
PAIR_LIMIT = 500
MOST_COMBINED = 20


def readable(name):
    """Sort key of an app as the interface shows it: an unnamed web app by its address, not by its browser's ID."""
    match = WEB_APP.fullmatch(name)
    return (match[1] + "/" + match[2].replace("_", "/") if match else name).casefold()


# All-time use tells apart two entries with the same name, and shows which ones are no longer used.
USED = """WITH used AS (SELECT s.identity_id id,SUM(a.seconds) seconds,MAX(a.date) last_used
    FROM sources s JOIN daily_apps a ON a.raw_id=s.raw_id WHERE a.seconds>0 GROUP BY s.identity_id) """


def catalog_page(db, payload):
    limit = max(1, min(50, int(payload.get("limit", 50))))
    offset = max(0, int(payload.get("offset", 0)))
    order = CATALOG_ORDERS.get(payload.get("sort", "name"))
    if order is None:
        raise ValueError("Unknown app order")
    db.create_function("readable", 1, readable, deterministic=True)
    clause = "EXISTS(SELECT 1 FROM sources s WHERE s.identity_id=i.id)" + search_filter(db, payload.get("search", ""))
    total = db.execute("SELECT COUNT(*) FROM identities i WHERE " + clause).fetchone()[0]
    rows = db.execute(USED + "SELECT i.id,u.seconds,u.last_used FROM identities i LEFT JOIN used u ON u.id=i.id WHERE "
                      + clause + f" ORDER BY {order} LIMIT ? OFFSET ?", (limit, offset)).fetchall()
    undo = undo_preview(db)
    return {"apps": [{**app_info(db, row["id"]), "seconds": row["seconds"] or 0, "last_used": row["last_used"]} for row in rows],
            "total": total, "offset": offset,
            "request_token": payload.get("request_token"), "undo_available": undo is not None,
            "undo_preview": undo}


def source_page(db, payload):
    offset = max(0, int(payload.get("offset", 0)))
    rows = [dict(row) for row in db.execute("SELECT * FROM sources ORDER BY raw_id LIMIT 50 OFFSET ?", (offset,))]
    return {"sources": rows, "offset": offset, "more": offset + len(rows) < db.execute("SELECT COUNT(*) FROM sources").fetchone()[0]}


def update_metadata(db, payload):
    records = payload.get("entries", [])
    if not isinstance(records, list) or len(records) > 50:
        raise ValueError("Supply at most 50 metadata entries")
    from desktop_metadata import enrich
    records = enrich(records) if payload.get("enrich", True) else records
    changed = 0
    with db:
        for record in records:
            raw = record.get("raw_id")
            source = db.execute("SELECT * FROM sources WHERE raw_id=?", (raw,)).fetchone()
            if not source:
                continue
            name = record.get("name", "")
            name = name.strip()[:512] if isinstance(name, str) else ""
            if name == raw:
                name = ""
            icon = copy_icon(db, record.get("icon_path", ""))
            values = {key: str(record.get(key, ""))[:512] or source[key] for key in ("desktop_id", "component_id", "source", "edition")}
            name, icon = name or source["name"], icon or source["icon"]
            if icon:
                # A combined app keeps the icon chosen for it, but an empty place takes the first one found.
                changed += db.execute("UPDATE identities SET icon=? WHERE id=? AND icon=''", (icon, source["identity_id"])).rowcount
            if [name, icon, *values.values()] == [source["name"], source["icon"], *[source[key] for key in values]]:
                continue
            db.execute("UPDATE sources SET name=?,icon=?,desktop_id=?,component_id=?,source=?,edition=? WHERE raw_id=?", (name, icon, *values.values(), raw))
            # Metadata updates never alter an identity mapping or overwrite a chosen merged name/icon.
            current = db.execute("SELECT * FROM identities WHERE id=?", (source["original_id"],)).fetchone()
            count = db.execute("SELECT COUNT(*) FROM sources WHERE identity_id=?", (source["original_id"],)).fetchone()[0]
            if count == 1 and current["name"] in (raw, source["name"]):
                db.execute("UPDATE identities SET name=?,icon=? WHERE id=?", (name or current["name"], icon or current["icon"], source["original_id"]))
            changed += 1
    return {"updated": changed}


def latest_merge(db):
    return db.execute("SELECT * FROM merges WHERE undone=0 ORDER BY seq DESC LIMIT 1").fetchone()


def undo_preview(db):
    merge = latest_merge(db)
    if not merge:
        return None
    return merge_review(db, merge)


def merge_review(db, merge):
    state = json.loads(merge["before_state"])
    restored_apps = []
    for identity in state["identities"]:
        source_ids = sorted(source["raw_id"] for source in state["sources"] if source["identity_id"] == identity["id"])
        restored_apps.append({"canonical_id": identity["id"], "name": identity["name"],
                              "icon": icon_url(db, identity["icon"]), "source_ids": source_ids})
    group = app_info(db, state["sources"][0]["raw_id"])
    return {"seq": merge["seq"], "created": merge["created"], "group": group,
            "membership_signature": membership_signature(db, [group["canonical_id"]]), "restored_apps": restored_apps}


def group_merge(db, identity):
    current = {row[0] for row in db.execute("SELECT raw_id FROM sources WHERE identity_id=?", (identity,))}
    if len(current) < 2:
        return None
    for merge in db.execute("SELECT * FROM merges WHERE undone=0 ORDER BY seq DESC"):
        saved = {row["raw_id"] for row in json.loads(merge["before_state"])["sources"]}
        if saved == current:
            return merge
    return None


def merged_groups(db, payload):
    limit = max(1, min(50, int(payload.get("limit", 50))))
    offset = max(0, int(payload.get("offset", 0)))
    clause = "FROM identities i WHERE (SELECT COUNT(*) FROM sources s WHERE s.identity_id=i.id)>1"
    total = db.execute("SELECT COUNT(*) " + clause).fetchone()[0]
    rows = db.execute("SELECT i.id " + clause + " ORDER BY lower(i.name),i.id LIMIT ? OFFSET ?", (limit, offset)).fetchall()
    from group_management import group_members
    groups = []
    for row in rows:
        merge = group_merge(db, row["id"])
        groups.append({"app": app_info(db, row["id"]), "review": merge_review(db, merge) if merge else None,
                       "members": group_members(db, row["id"]), "membership_signature": membership_signature(db, [row["id"]])})
    return {"groups": groups, "total": total, "offset": offset, "request_token": payload.get("request_token")}


def invalidate_identities(db, ids):
    for identity in ids:
        db.execute("UPDATE snapshots SET dirty=1 WHERE EXISTS(SELECT 1 FROM daily_apps a JOIN sources s ON s.raw_id=a.raw_id WHERE s.identity_id=? AND a.date BETWEEN snapshots.start AND snapshots.end)", (identity,))


def selected_identities(db, payload):
    ids = payload.get("app_ids")
    if not isinstance(ids, list) or not 2 <= len(ids) <= 20 or any(not isinstance(value, str) for value in ids):
        raise ValueError("Select between two and twenty apps")
    identities = list(dict.fromkeys(resolve_id(db, value) for value in ids))
    if len(identities) < 2 or any(not db.execute("SELECT 1 FROM sources WHERE identity_id=?", (value,)).fetchone() for value in identities):
        raise ValueError("Select distinct existing apps")
    return identities


def membership_signature(db, identities):
    placeholders = ",".join("?" for _ in identities)
    rows = [tuple(row) for row in db.execute(f"SELECT raw_id,identity_id FROM sources WHERE identity_id IN ({placeholders}) ORDER BY raw_id", identities)]
    return hashlib.sha256(json.dumps(rows).encode()).hexdigest()


def merge_apps(db, payload):
    if payload.get("confirm") is not True:
        raise ValueError("Combining apps requires confirmation")
    identities = selected_identities(db, payload)
    if payload.get("membership_signature") and payload["membership_signature"] != membership_signature(db, identities):
        raise ValueError("App identities changed. Refresh the combination preview before confirming.")
    target = identities[0]
    name = str(payload.get("name", "")).strip() or app_info(db, target)["name"]
    if len(name) > 512:
        raise ValueError("Choose a shorter display name")
    icon = str(payload.get("icon_hash", "")) or app_info(db, target)["icon_hash"]
    valid_icons = {app_info(db, value)["icon_hash"] for value in identities}
    if icon not in valid_icons:
        raise ValueError("Choose an icon from the selected apps")
    placeholders = ",".join("?" for _ in identities)
    with db:
        before = {"identities": [dict(row) for row in db.execute(f"SELECT * FROM identities WHERE id IN ({placeholders})", identities)],
                  "sources": [dict(row) for row in db.execute(f"SELECT raw_id,identity_id FROM sources WHERE identity_id IN ({placeholders})", identities)]}
        invalidate_identities(db, identities)
        db.execute(f"UPDATE sources SET identity_id=? WHERE identity_id IN ({placeholders})", [target, *identities])
        db.execute("UPDATE identities SET name=?,icon=? WHERE id=?", (name, icon, target))
        db.execute("INSERT INTO merges(before_state,created) VALUES (?,?)", (json.dumps(before), dt.datetime.now(dt.timezone.utc).isoformat()))
    return {"app": app_info(db, target), "merged": True}


def undo_merge(db, payload):
    if payload.get("confirm") is not True:
        raise ValueError("Undo requires confirmation")
    identity = payload.get("group_id")
    merge = group_merge(db, resolve_id(db, identity)) if identity else latest_merge(db)
    if not merge:
        raise ValueError("No merge to undo")
    # A stale review must never undo a different group after another window changes merge history.
    if "merge_seq" in payload and payload["merge_seq"] != merge["seq"]:
        raise ValueError("App groups changed. Review the latest merge before unmerging.")
    if identity and payload.get("membership_signature") != membership_signature(db, [resolve_id(db, identity)]):
        raise ValueError("App groups changed. Review the group before unmerging.")
    state = json.loads(merge["before_state"])
    with db:
        current_ids = {resolve_id(db, row["raw_id"]) for row in state["sources"]}
        invalidate_identities(db, current_ids)
        for row in state["identities"]:
            db.execute("UPDATE identities SET name=?,icon=? WHERE id=?", (row["name"], row["icon"], row["id"]))
        for row in state["sources"]:
            db.execute("UPDATE sources SET identity_id=? WHERE raw_id=?", (row["identity_id"], row["raw_id"]))
        db.execute("UPDATE merges SET undone=1 WHERE seq=?", (merge["seq"],))
    return {"undone": merge["seq"]}


def suggestions(db, payload):
    selected = resolve_id(db, payload.get("app_id", ""))
    queries = []
    for rank, field in enumerate(("component_id", "desktop_id", "name")):
        non_generic = " AND lower(a.name) NOT IN ('electron','python','java','unknown')" if field == "name" else ""
        queries.append(f"SELECT a.identity_id a,b.identity_id b,{rank} reason FROM sources a JOIN sources b ON lower(a.{field})=lower(b.{field}) AND a.edition=b.edition AND a.identity_id<b.identity_id WHERE a.{field}<>''" + non_generic)
    prefix = "WITH candidates AS (" + " UNION ALL ".join(queries) + "),pairs AS (SELECT c.a,c.b,MIN(c.reason) reason FROM candidates c LEFT JOIN dismissed d ON d.a=c.a AND d.b=c.b WHERE d.a IS NULL AND (?='' OR c.a=? OR c.b=?) GROUP BY c.a,c.b) "
    args = (selected, selected, selected)
    offset = max(0, int(payload.get("offset", 0)))
    rows = db.execute(prefix + f"SELECT * FROM pairs ORDER BY a,b LIMIT {PAIR_LIMIT}", args)
    reasons = ("Shared AppStream component ID", "Shared desktop application ID", "Matching installed display names")
    used = {row["id"]: row for row in db.execute(USED + "SELECT * FROM used")}
    found = []
    for group, reason in clusters(rows):
        apps = [{**app_info(db, identity), "seconds": used[identity]["seconds"] if identity in used else 0,
                 "last_used": used[identity]["last_used"] if identity in used else None} for identity in group]
        apps.sort(key=lambda app: (-app["seconds"], app["canonical_id"]))
        found.append({"apps": apps[:MOST_COMBINED], "reason": reasons[reason]})
    found.sort(key=lambda item: (-sum(app["seconds"] for app in item["apps"]), item["apps"][0]["name"].casefold()))
    return {"suggestions": found[offset:offset + 50], "total": len(found), "offset": offset, "request_token": payload.get("request_token")}


def clusters(pairs):
    """Pairs that share an app are one question: three entries of one app are three pairs, but one decision."""
    groups = []
    for pair in pairs:
        joined, apart = {pair["a"], pair["b"]}, []
        reason = pair["reason"]
        for members, other in groups:
            if members & joined:
                joined |= members
                reason = min(reason, other)
            else:
                apart.append((members, other))
        groups = [*apart, (joined, reason)]
    return [(sorted(members), reason) for members, reason in groups]


def dismiss_suggestion(db, payload):
    ids = sorted(selected_identities(db, payload))
    if len(ids) < 2:
        raise ValueError("Choose at least two apps to keep apart")
    with db:
        db.executemany("INSERT OR IGNORE INTO dismissed VALUES (?,?)", combinations(ids, 2))
    return {"dismissed": True}
