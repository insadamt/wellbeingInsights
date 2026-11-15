"""Validated backup, transactional restore, and CSV export; depends on store/std lib."""

import csv
import datetime as dt
import json
import os
from pathlib import Path
import sqlite3
import tempfile

from store import SCHEMA_VERSION, metadata, parse_date, read_days, seconds, set_metadata, validate_day

FORMAT = "wellbeingInsights"


def destination(value):
    if not isinstance(value, str) or not value or not Path(value).expanduser().is_absolute():
        raise ValueError("Choose an absolute file path")
    return Path(value).expanduser()


def atomic_output(path, writer):
    # A failed export must leave an existing backup intact.
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", newline="", dir=path.parent,
                                     prefix=".wellbeing-", delete=False) as stream:
        temporary = Path(stream.name)
        try:
            writer(stream)
            stream.flush()
            os.fsync(stream.fileno())
            stream.close()
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def ensure_external_path(db, path):
    database = Path(db.execute("PRAGMA database_list").fetchone()[2]).resolve()
    if path.resolve() in {database, Path(str(database) + "-journal"),
                          Path(str(database) + "-wal"), Path(str(database) + "-shm")}:
        raise ValueError("Choose a path outside the active database")


def backup(db, payload):
    path = destination(payload["path"])
    ensure_external_path(db, path)
    rows = [dict(row) for row in db.execute("SELECT * FROM days ORDER BY date")]
    for row in rows:
        for key in ("apps", "source_apps", "offset_apps"):
            row[key] = json.loads(row[key])
    data = {"format": FORMAT, "version": SCHEMA_VERSION, "days": rows, "metadata": metadata(db)}
    atomic_output(path, lambda stream: json.dump(data, stream, ensure_ascii=False))
    return {"path": str(path), "days": len(rows)}


def validated_backup(data):
    if not isinstance(data, dict) or data.get("format") != FORMAT or type(data.get("version")) is not int or data["version"] != SCHEMA_VERSION:
        raise ValueError("Unsupported backup format or version")
    rows = data.get("days")
    meta = data.get("metadata")
    if not isinstance(rows, list) or not isinstance(meta, dict):
        raise ValueError("Invalid backup contents")
    result, seen = [], set()
    for row in rows:
        day = validate_day(row)
        if day["date"] in seen:
            raise ValueError("Duplicate backup date")
        seen.add(day["date"])
        source = validate_day({"date": day["date"], "active": row.get("source_active"), "apps": row.get("source_apps")})
        offset = validate_day({"date": day["date"], "active": row.get("offset_active"), "apps": row.get("offset_apps")})
        apps = dict(offset["apps"])
        for app, value in source["apps"].items():
            apps[app] = apps.get(app, 0) + value
        if day["active"] != source["active"] + offset["active"] or day["apps"] != apps:
            raise ValueError("Inconsistent source and archive totals")
        if type(row.get("observed")) is not int or row["observed"] not in (0, 1):
            raise ValueError("Invalid observation marker")
        result.append((day["date"], day["active"], json.dumps(apps), source["active"],
                       json.dumps(source["apps"]), offset["active"], json.dumps(offset["apps"]), row["observed"]))
    if any(key not in ("last_sync", "ingest_floor") or not isinstance(value, str) for key, value in meta.items()):
        raise ValueError("Invalid backup metadata")
    if "ingest_floor" in meta:
        parse_date(meta["ingest_floor"])
    if "last_sync" in meta:
        dt.datetime.fromisoformat(meta["last_sync"])
    return result, meta


def restore(db, payload):
    path = destination(payload["path"])
    ensure_external_path(db, path)
    with path.open(encoding="utf-8") as stream:
        rows, meta = validated_backup(json.load(stream))
    database = Path(db.execute("PRAGMA database_list").fetchone()[2])
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%S%f")
    recovery = database.with_name(f"before-restore-{stamp}.sqlite3")
    with sqlite3.connect(recovery) as recovery_db:
        os.chmod(recovery, 0o600)
        db.backup(recovery_db)
    with db:
        db.execute("DELETE FROM days")
        db.execute("DELETE FROM metadata")
        db.executemany("INSERT INTO days VALUES (?, ?, ?, ?, ?, ?, ?, ?)", rows)
        for key, value in meta.items():
            set_metadata(db, key, value)
    return {"restored": len(rows), "recovery_backup": str(recovery)}


def export_csv(db, payload):
    start, end = parse_date(payload["start"]), parse_date(payload["end"])
    if end < start:
        raise ValueError("Invalid export range")
    path = destination(payload["path"])
    ensure_external_path(db, path)
    rows = read_days(db, start.isoformat(), end.isoformat())

    def write(stream):
        writer = csv.writer(stream)
        writer.writerow(["date", "kind", "app_id", "seconds", "observed"])
        for day in rows:
            writer.writerow([day["date"], "total", "", day["active"], day["observed"]])
            for app, value in sorted(day["apps"].items()):
                # Spreadsheet programs must not treat an app ID as a formula.
                safe_app = "'" + app if app.startswith(("=", "+", "-", "@", "\t", "\r")) else app
                writer.writerow([day["date"], "app", safe_app, value, day["observed"]])
    atomic_output(path, write)
    return {"path": str(path), "days": len(rows)}
