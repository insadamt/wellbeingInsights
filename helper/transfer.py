"""Backup, a look at a backup, transactional restore, and CSV export.

Why: a backup is the only way back and the way to another computer, so it carries everything a new computer needs, and a
file is built into a complete archive of its own before anything replaces the live one. Parts added after version 13 are
optional and unknown to older plugins, which skip them. Depends on the stores and their backup modules.
"""

from contextlib import contextmanager
import csv
import datetime as dt
import json
import os
from pathlib import Path
import sqlite3
import tempfile

from activity import activity_rows, add_day
from store import archive_path, connect, first_day, metadata, parse_date, set_metadata, validate_day
from schema import ensure_source
from catalog import app_info
from keyboard_store import TABLES as KEYBOARD_TABLES, restore_backup as restore_keyboard, write_backup as write_keyboard
from pointing_store import TABLES as POINTING_TABLES, backup_data as pointing_backup, restore_backup as restore_pointing
from device_registry import HARDWARE_TABLES, TABLES as DEVICE_TABLES, migrate_legacy, promote_legacy_history
from device_backup import backup_data as device_backup, restore as restore_devices
from peripheral_backup import TABLES as PERIPHERAL_TABLES, write as write_peripherals, restore as restore_peripherals
from network_schema import TABLES as NETWORK_TABLES, write_backup as write_network, restore_backup as restore_network
from icons import asset_directory, decode_asset, encoded_assets, save_icon
import ai_backup
import computers
import running_total
import safety_copies

FORMAT = "wellbeingInsights"
BACKUP_VERSION = 13
CATALOG_TABLES = {
    "identities": ("id", "name", "icon"),
    "sources": ("raw_id", "identity_id", "original_id", "name", "icon", "desktop_id", "component_id", "source", "edition"),
    "merges": ("seq", "before_state", "created", "undone"),
    "dismissed": ("a", "b"),
}
MAX_TILES = 16384
# Everything a changed or cut file can cause while it is read into an empty archive.
DEFECTS = (ValueError, LookupError, TypeError, AttributeError, OverflowError, sqlite3.IntegrityError, sqlite3.ProgrammingError)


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


def carried_settings(value):
    """The settings a backup carries; anything unknown or out of range is left out, never an error."""
    value = value if isinstance(value, dict) else {}
    result = {}
    if value.get("metric") in ("screen_time", "openings", "switches"):
        result["metric"] = value["metric"]
    if value.get("changes") in ("percent", "multiple"):
        result["changes"] = value["changes"]
    if value.get("compare") in ("point", "whole"):
        result["compare"] = value["compare"]
    if type(value.get("interval")) is int and 1 <= value["interval"] <= 3600:
        result["interval"] = value["interval"]
    if isinstance(value.get("tiles"), dict) and len(json.dumps(value["tiles"])) <= MAX_TILES:
        result["tiles"] = value["tiles"]
    return result


def backup(db, payload):
    """A backup somebody asked for; the archive remembers when."""
    path = destination(payload["path"])
    ensure_external_path(db, path)
    saved = write_backup(db, path, payload.get("settings"))
    with db:
        set_metadata(db, "last_backup", saved)
    return {"path": str(path), "days": db.execute("SELECT COUNT(*) FROM days").fetchone()[0], "saved": saved}


def write_backup(db, path, settings):
    saved = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")

    def write(stream):
        header = {"format": FORMAT, "version": BACKUP_VERSION, "saved": saved, "settings": carried_settings(settings),
                  "running": running_total.backup_data(db),
                  "metadata": {key: value for key, value in metadata(db).items() if key in ("last_sync", "ingest_floor")},
                  "catalog": {table: [dict(row) for row in db.execute(f"SELECT * FROM {table}")] for table in CATALOG_TABLES}}
        stream.write(json.dumps(header, ensure_ascii=False)[:-1] + ',"icons":{')
        for index, (name, value) in enumerate(encoded_assets(db)):
            stream.write(("," if index else "") + json.dumps(name) + ":" + json.dumps(value))
        stream.write('},"days":[')
        for index, item in enumerate(db.execute("SELECT * FROM days ORDER BY date")):
            row = dict(item)
            for key in ("apps", "source_apps", "offset_apps"):
                row[key] = json.loads(row[key])
            stream.write(("," if index else "") + json.dumps(row, ensure_ascii=False))
        stream.write('],"computers":' + json.dumps(computers.backup_data(db), ensure_ascii=False) + ',"activity":[')
        for index, (date,) in enumerate(db.execute("SELECT date FROM activity_days ORDER BY date")):
            apps = {row["raw_id"]: {"openings": row["openings"], "switches": row["switches"]}
                    for row in db.execute("SELECT raw_id,openings,switches FROM daily_activity WHERE date=?", (date,))}
            stream.write(("," if index else "") + json.dumps({"date": date, "apps": apps}, ensure_ascii=False))
        stream.write('],"keyboard":{')
        write_keyboard(db, stream)
        stream.write('}, "pointing":' + json.dumps(pointing_backup(db), ensure_ascii=False) + ', "devices":' + json.dumps(device_backup(db), ensure_ascii=False) + ',"peripherals":')
        write_peripherals(db, stream)
        stream.write(',"network":')
        write_network(db, stream)
        stream.write(',"ai":')
        ai_backup.write_backup(db, stream)
        stream.write("}")
    # The Network companion can write while the helper is preparing a backup.
    with db:
        db.execute("BEGIN")
        atomic_output(path, write)
    return saved


def read_backup(path):
    """The file's content, or a reason a person can act on."""
    try:
        with path.open(encoding="utf-8") as stream:
            data = json.load(stream)
    except ValueError as error:
        raise ValueError("This file is not a Digital Activity backup, or it was cut off.") from error
    except OSError as error:
        raise ValueError(f"The file could not be read: {error.strerror}.") from error
    if not isinstance(data, dict) or data.get("format") != FORMAT or type(data.get("version")) is not int:
        raise ValueError("This file is not a Digital Activity backup.")
    if not 1 <= data["version"] <= BACKUP_VERSION:
        raise ValueError("A newer version of Digital Activity made this backup. Update the app on this computer first.")
    return data


def validated_backup(data):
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
    if any(key not in ("last_sync", "ingest_floor", "checkpoint_batch") or not isinstance(value, str) for key, value in meta.items()):
        raise ValueError("Invalid backup metadata")
    if "ingest_floor" in meta:
        parse_date(meta["ingest_floor"])
    if "last_sync" in meta:
        dt.datetime.fromisoformat(meta["last_sync"])
    return result, {key: value for key, value in meta.items() if key != "checkpoint_batch"}


def restore_catalog(candidate, data):
    catalog, assets = data.get("catalog"), data.get("icons")
    if not isinstance(catalog, dict) or set(catalog) != set(CATALOG_TABLES) or not isinstance(assets, dict):
        raise ValueError("Invalid app catalog backup")
    decoded = {name: decode_asset(name, value) for name, value in assets.items()}
    for table, columns in CATALOG_TABLES.items():
        if not isinstance(catalog[table], list):
            raise ValueError("Invalid catalog table")
        for row in catalog[table]:
            if not isinstance(row, dict) or set(row) != set(columns):
                raise ValueError("Invalid catalog record")
            for field, value in row.items():
                if field in ("seq", "undone"):
                    if type(value) is not int or value < 0 or field == "undone" and value not in (0, 1):
                        raise ValueError("Invalid merge history")
                elif not isinstance(value, str) or not value and field in ("id", "raw_id", "identity_id", "original_id", "a", "b"):
                    raise ValueError("Invalid app identity")
            if row.get("icon") and row["icon"] not in decoded:
                # The file of an icon can get lost; the history of its app must not go with it.
                row["icon"] = ""
            candidate.execute(f"INSERT INTO {table}({','.join(columns)}) VALUES ({','.join('?' for _ in columns)})", [row[key] for key in columns])
    identities = {row[0] for row in candidate.execute("SELECT id FROM identities")}
    sources = {row[0] for row in candidate.execute("SELECT raw_id FROM sources")}
    for row in candidate.execute("SELECT seq,before_state,created FROM merges").fetchall():
        state = json.loads(row["before_state"])
        dt.datetime.fromisoformat(row["created"])
        if set(state) != {"identities", "sources"} or not isinstance(state["identities"], list) or not isinstance(state["sources"], list):
            raise ValueError("Invalid merge rollback state")
        for identity in state["identities"]:
            if set(identity) != {"id", "name", "icon"} or identity["id"] not in identities or not isinstance(identity["name"], str) or not isinstance(identity["icon"], str):
                raise ValueError("Invalid saved app presentation")
            if identity["icon"] not in decoded:
                identity["icon"] = ""
        for source in state["sources"]:
            if set(source) != {"raw_id", "identity_id"} or source["raw_id"] not in sources or source["identity_id"] not in identities:
                raise ValueError("Invalid saved identity mapping")
        candidate.execute("UPDATE merges SET before_state=? WHERE seq=?", (json.dumps(state), row["seq"]))
    for row in candidate.execute("SELECT a,b FROM dismissed"):
        if row[0] not in identities or row[1] not in identities:
            raise ValueError("Invalid dismissed suggestion")
    return decoded


def fill(db, candidate, data):
    """Every part of a backup into an empty archive, checked on the way; returns its icons."""
    version = data["version"]
    rows, meta = validated_backup(data)
    icons = restore_catalog(candidate, data) if version >= 2 else {}
    candidate.executemany("INSERT INTO days VALUES (?,?,?,?,?,?,?,?)", rows)
    for row in rows:
        for raw_id, value in json.loads(row[2]).items():
            if version == 1:
                ensure_source(candidate, raw_id)
            candidate.execute("INSERT INTO daily_apps VALUES (?,?,?)", (row[0], raw_id, value))
    computers.restore(candidate, data.get("computers", []))
    running_total.restore(candidate, data.get("running", {}))
    if version >= 3:
        for date, apps in activity_rows(data.get("activity")):
            add_day(candidate, date, apps, restore=True)
    if version >= 4:
        restore_keyboard(candidate, data.get("keyboard"), version)
    if version >= 6:
        restore_pointing(candidate, data.get("pointing"))
    if version >= 7:
        restore_devices(candidate, data.get("devices"), version)
    else:
        migrate_legacy(candidate)
    if version < 9:
        promote_legacy_history(candidate)
    if version >= 10:
        restore_peripherals(candidate, data.get("peripherals"))
    if version >= 11:
        restore_network(candidate, data.get("network"))
    # Older backups have no AI Activity section; the live AI data is kept instead.
    if version >= 12:
        ai_backup.restore(candidate, data.get("ai"), version)
    else:
        ai_backup.preserve(db, candidate)
    ai_backup.next_generation(db, candidate)
    if data.get("saved") is not None:
        meta["last_backup"] = dt.datetime.fromisoformat(data["saved"]).isoformat()
    for key, value in meta.items():
        set_metadata(candidate, key, value)
    return icons


@contextmanager
def candidate_archive(db, data):
    """A complete archive made from a backup, apart from the live one. Any defect rejects the whole file."""
    with tempfile.TemporaryDirectory(prefix="wellbeing-restore-") as folder:
        candidate = connect(Path(folder) / "candidate.sqlite3")
        try:
            try:
                with candidate:
                    icons = fill(db, candidate, data)
            except DEFECTS as error:
                raise ValueError("This backup is damaged and cannot be restored.") from error
            yield candidate, icons
        finally:
            candidate.close()


def restore(db, payload):
    path = destination(payload["path"])
    ensure_external_path(db, path)
    data = read_backup(path)
    with candidate_archive(db, data) as (candidate, icons):
        database = Path(db.execute("PRAGMA database_list").fetchone()[2])
        stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%S%f")
        recovery = database.with_name(f"before-restore-{stamp}.json")
        write_backup(db, recovery, payload.get("settings"))
        for name, value in icons.items():
            save_icon(db, value, name.split(".")[-1])
        candidate.backup(db)
    return {"restored": len(data["days"]), "recovery_backup": str(recovery), "settings": carried_settings(data.get("settings"))}


def check(db, payload):
    """What a file holds beside what is recorded now. The file is read as for a restore, so what it shows can be restored."""
    from overview_reports import query

    def summary(archive):
        tracks = query(archive, {"kind": "all", "anchor": payload["today"], "today": payload["today"]})["tracks"]
        return {"since": first_day(archive), "totals": {track["id"]: track["total"] for track in tracks}}
    path = destination(payload["path"])
    ensure_external_path(db, path)
    data = read_backup(path)
    with candidate_archive(db, data) as (candidate, _):
        held = summary(candidate)
    return {"request_token": payload.get("request_token"), "saved": data.get("saved"), "version": data["version"],
            "bytes": path.stat().st_size, "settings": bool(carried_settings(data.get("settings"))),
            "keeps_ai": data["version"] < 12, "backup": held, "archive": summary(db)}


def export_csv(db, payload):
    start, end = parse_date(payload["start"]), parse_date(payload["end"])
    if end < start:
        raise ValueError("Invalid export range")
    path = destination(payload["path"])
    ensure_external_path(db, path)

    def write(stream):
        writer = csv.writer(stream)
        writer.writerow(["date", "kind", "app_id", "seconds", "observed", "canonical_id", "app_name"])
        for day in db.execute("SELECT date,active,observed FROM days WHERE date BETWEEN ? AND ? ORDER BY date", (str(start), str(end))):
            writer.writerow([day["date"], "total", "", day["active"], day["observed"], "", ""])
            for app, value in db.execute("SELECT raw_id,seconds FROM daily_apps WHERE date=? ORDER BY raw_id", (day["date"],)):
                # Spreadsheet programs must not treat an app ID as a formula.
                safe_app = "'" + app if app.startswith(("=", "+", "-", "@", "\t", "\r")) else app
                info = app_info(db, app)
                name = info["name"]
                if name.startswith(("=", "+", "-", "@", "\t", "\r")):
                    name = "'" + name
                writer.writerow([day["date"], "app", safe_app, value, day["observed"], info["canonical_id"], name])
    atomic_output(path, write)
    return {"path": str(path), "days": db.execute("SELECT COUNT(*) FROM days WHERE date BETWEEN ? AND ?", (str(start), str(end))).fetchone()[0]}


def archive_status(db):
    """Where the archive is, how much it takes, since when it records and when it was last saved; for the settings page."""
    path, saved = archive_path(), metadata(db)
    files = [path, path.with_name(path.name + "-wal")]
    return {"path": str(path), "bytes": sum(file.stat().st_size for file in files if file.exists()), "since": first_day(db),
            "copies": safety_copies.summary(db),
            **{key: saved.get(key) for key in ("last_sync", "last_backup", "ai_last_import")}}


def clear_archive(db, today):
    with db:
        ai_backup.clear(db)
        computers.clear(db)
        for table in ("network_runtime", *reversed(NETWORK_TABLES), "screen_receipt", *reversed(PERIPHERAL_TABLES), *reversed(HARDWARE_TABLES), *reversed(DEVICE_TABLES), "keyboard_receipt", *reversed(KEYBOARD_TABLES), *reversed(POINTING_TABLES)):
            db.execute(f"DELETE FROM {table}")
        for table in ("app_snapshots", "snapshots", "snapshot_cursor", "daily_activity", "activity_days", "activity_receipts", "daily_apps", "merges", "dismissed", "sources", "identities", "days"):
            db.execute(f"DELETE FROM {table}")
        # The AI import generation and floor must survive so a running importer stops and old history stays deleted.
        db.execute("DELETE FROM metadata WHERE key NOT IN ('ai_generation','ai_floor_ms')")
        set_metadata(db, "ingest_floor", parse_date(today))
    for path in asset_directory(db).glob("*"):
        if path.is_file():
            path.unlink()
    return {"cleared": True}
