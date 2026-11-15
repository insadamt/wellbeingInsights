"""JSON stdin/stdout entrypoint for the DMS QML plugin; depends on Python 3 std lib."""

import datetime as dt
import json
import os
from pathlib import Path
import sys

from analytics import query
from store import archive_path, connect, ingest, metadata, parse_date, set_metadata
from transfer import backup, export_csv, restore


def execute(db, request):
    operation = request.get("operation")
    if operation == "ingest":
        return ingest(db, request)
    if operation == "query":
        return query(db, request)
    if operation == "backup":
        return backup(db, request)
    if operation == "restore":
        if request.get("confirm") is not True:
            raise ValueError("Restoration requires explicit confirmation")
        return restore(db, request)
    if operation == "export":
        return export_csv(db, request)
    if operation == "clear":
        if request.get("confirm") is not True:
            raise ValueError("Deletion requires explicit confirmation")
        today = parse_date(request.get("today", dt.date.today().isoformat()))
        with db:
            db.execute("DELETE FROM days")
            db.execute("DELETE FROM metadata")
            set_metadata(db, "ingest_floor", today)
        return {"cleared": True}
    if operation == "status":
        return {"path": str(archive_path()), **metadata(db)}
    raise ValueError("Unknown operation")


def main():
    os.umask(0o077)
    try:
        request = json.load(sys.stdin)
        if not isinstance(request, dict):
            raise ValueError("Expected a JSON request object")
        db = connect(archive_path())
        try:
            result = execute(db, request)
        finally:
            db.close()
        print(json.dumps({"ok": True, "result": result}, ensure_ascii=False))
        return 0
    except Exception as error:
        print(f"Wellbeing Insights: {error}", file=sys.stderr)
        print(json.dumps({"ok": False, "error": str(error)}))
        return 1


if __name__ == "__main__":
    sys.exit(main())
