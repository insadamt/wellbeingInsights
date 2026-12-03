"""Migration from input-only device ownership to shared input and display ownership."""

from device_registry import HARDWARE_SCHEMA, SCHEMA

OWNERSHIP = ("device_entities", "device_links", "device_hardware", "device_history", "device_evidence")


def add_screens(db):
    # SQLite rewrites dependent foreign keys on rename. Recreate the whole ownership chain
    # in dependency order, then remove the old chain in reverse within the same transaction.
    for index in ("device_hardware_owner", "device_history_hardware"):
        db.execute(f"DROP INDEX {index}")
    for table in reversed(OWNERSHIP):
        db.execute(f"ALTER TABLE {table} RENAME TO old_{table}")
    for statement in (*SCHEMA[:2], *HARDWARE_SCHEMA):
        db.execute(statement)
    for table in OWNERSHIP:
        db.execute(f"INSERT INTO {table} SELECT * FROM old_{table}")
    for table in reversed(OWNERSHIP):
        db.execute(f"DROP TABLE old_{table}")
