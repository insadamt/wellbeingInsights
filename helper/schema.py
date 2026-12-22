"""Archive version check and source identities; the upgrade itself lives in migrations.py and loads only when needed."""
import uuid

SCHEMA_VERSION = 14


def identity_id(raw_id):
    return "app_" + uuid.uuid5(uuid.NAMESPACE_URL, "wellbeingInsights:" + raw_id).hex


def ensure_source(db, raw_id):
    identity = identity_id(raw_id)
    db.execute("INSERT OR IGNORE INTO identities(id,name,icon) VALUES (?,?, '')", (identity, raw_id))
    db.execute("INSERT OR IGNORE INTO sources(raw_id,identity_id,original_id) VALUES (?,?,?)", (raw_id, identity, identity))
    return identity


def upgrade(db, path):
    version = db.execute("PRAGMA user_version").fetchone()[0]
    if version not in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, SCHEMA_VERSION):
        raise ValueError("Unsupported archive schema version")
    if version == SCHEMA_VERSION:
        return
    # Loading every store's tables takes longer than most requests, and an archive is upgraded once.
    from migrations import migrate
    migrate(db, path, version)
