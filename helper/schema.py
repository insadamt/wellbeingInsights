"""Transactional catalog/index/snapshot migration; depends on the existing daily archive and SQLite."""
import datetime as dt
import json
import os
from pathlib import Path
import sqlite3
import uuid
from contextlib import closing

from keyboard_store import HOLD_SCHEMA, REPEAT_SCHEMA, SCHEMA as KEYBOARD_SCHEMA

from pointing_store import SCHEMA as POINTING_SCHEMA

from device_registry import HARDWARE_SCHEMA, SCHEMA as DEVICE_SCHEMA, migrate_legacy, promote_legacy_history

from device_schema import add_screens
from pointing_metrics import SCHEMA as POINTING_METRICS_SCHEMA
from screen_store import SCHEMA as SCREEN_SCHEMA

from network_schema import SCHEMA as NETWORK_SCHEMA

from ai_schema import BILL_TERMS_MIGRATION, REPORT_INDEX_MIGRATION, SCHEMA as AI_SCHEMA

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
    if version in (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13):
        stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%S%f")
        recovery = Path(path).with_name(f"before-schema-{SCHEMA_VERSION}-{stamp}.sqlite3")
        with closing(sqlite3.connect(recovery)) as target:
            os.chmod(recovery, 0o600)
            db.backup(target)
    with db:
        db.execute("BEGIN IMMEDIATE")
        # Another helper can finish upgrading while this connection waits for the writer.
        version = db.execute("PRAGMA user_version").fetchone()[0]
        if version == SCHEMA_VERSION:
            return
        if version < 2:
            create_usage_index(db)
        if version < 3:
            db.execute("CREATE TABLE activity_days(date TEXT PRIMARY KEY, openings INTEGER NOT NULL, switches INTEGER NOT NULL)")
            db.execute("CREATE TABLE daily_activity(date TEXT NOT NULL REFERENCES activity_days(date) ON DELETE CASCADE,raw_id TEXT NOT NULL REFERENCES sources(raw_id),openings INTEGER NOT NULL,switches INTEGER NOT NULL,PRIMARY KEY(date,raw_id))")
            db.execute("CREATE INDEX daily_activity_source ON daily_activity(raw_id,date)")
            db.execute("CREATE TABLE activity_receipts(session TEXT PRIMARY KEY, sequence INTEGER NOT NULL)")
        if version < 4:
            for statement in KEYBOARD_SCHEMA:
                db.execute(statement)
        if version < 5:
            for statement in REPEAT_SCHEMA:
                db.execute(statement)
        if version < 6:
            for statement in POINTING_SCHEMA:
                db.execute(statement)
        if version < 7:
            for statement in DEVICE_SCHEMA:
                db.execute(statement)
            migrate_legacy(db)
        if version < 8:
            for statement in HOLD_SCHEMA:
                db.execute(statement)
        if version < 9:
            for statement in HARDWARE_SCHEMA:
                db.execute(statement)
            promote_legacy_history(db)
        elif version == 9:
            add_screens(db)
        if version < 10:
            for statement in (*POINTING_METRICS_SCHEMA, *SCREEN_SCHEMA):
                db.execute(statement)
        if version == 12:
            # Bills saved before schema 13 keep their values; their new terms stay NULL (none recorded).
            for statement in BILL_TERMS_MIGRATION:
                db.execute(statement)
        for statement in (*REPORT_INDEX_MIGRATION, *NETWORK_SCHEMA, *AI_SCHEMA):
            db.execute(statement)
        db.execute(f"PRAGMA user_version = {SCHEMA_VERSION}")


def create_usage_index(db):
    statements = [
        "CREATE TABLE IF NOT EXISTS days(date TEXT PRIMARY KEY, active INTEGER NOT NULL, apps TEXT NOT NULL, source_active INTEGER NOT NULL, source_apps TEXT NOT NULL, offset_active INTEGER NOT NULL, offset_apps TEXT NOT NULL, observed INTEGER NOT NULL)",
        "CREATE TABLE IF NOT EXISTS metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL)",
        "CREATE TABLE identities(id TEXT PRIMARY KEY,name TEXT NOT NULL,icon TEXT NOT NULL DEFAULT '')",
        "CREATE TABLE sources(raw_id TEXT PRIMARY KEY,identity_id TEXT NOT NULL REFERENCES identities(id),original_id TEXT NOT NULL REFERENCES identities(id),name TEXT NOT NULL DEFAULT '',icon TEXT NOT NULL DEFAULT '',desktop_id TEXT NOT NULL DEFAULT '',component_id TEXT NOT NULL DEFAULT '',source TEXT NOT NULL DEFAULT 'unknown',edition TEXT NOT NULL DEFAULT 'stable')",
        "CREATE INDEX sources_identity ON sources(identity_id)",
        "CREATE INDEX sources_component ON sources(lower(component_id),edition,identity_id)",
        "CREATE INDEX sources_desktop ON sources(lower(desktop_id),edition,identity_id)",
        "CREATE INDEX sources_name ON sources(lower(name),edition,identity_id)",
        "CREATE TABLE daily_apps(date TEXT NOT NULL REFERENCES days(date) ON DELETE CASCADE,raw_id TEXT NOT NULL REFERENCES sources(raw_id),seconds INTEGER NOT NULL,PRIMARY KEY(date,raw_id))",
        "CREATE INDEX daily_apps_source ON daily_apps(raw_id,date)",
        "CREATE TABLE snapshots(kind TEXT NOT NULL,start TEXT NOT NULL,end TEXT NOT NULL,first_day INTEGER NOT NULL,data TEXT,dirty INTEGER NOT NULL DEFAULT 1,PRIMARY KEY(kind,start,end,first_day))",
        "CREATE TABLE app_snapshots(kind TEXT NOT NULL,start TEXT NOT NULL,end TEXT NOT NULL,first_day INTEGER NOT NULL,app_id TEXT NOT NULL,data TEXT NOT NULL,PRIMARY KEY(kind,start,end,first_day,app_id))",
        "CREATE TABLE merges(seq INTEGER PRIMARY KEY AUTOINCREMENT,before_state TEXT NOT NULL,created TEXT NOT NULL,undone INTEGER NOT NULL DEFAULT 0)",
        "CREATE TABLE dismissed(a TEXT NOT NULL,b TEXT NOT NULL,PRIMARY KEY(a,b))",
        "CREATE TABLE snapshot_cursor(first_day INTEGER PRIMARY KEY,after_date TEXT NOT NULL)",
    ]
    for statement in statements:
        db.execute(statement)
    for row in db.execute("SELECT date,apps FROM days"):
        for raw_id, value in json.loads(row["apps"]).items():
            ensure_source(db, raw_id)
            db.execute("INSERT INTO daily_apps VALUES (?,?,?)", (row["date"], raw_id, value))
