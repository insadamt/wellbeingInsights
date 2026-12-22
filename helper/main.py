"""JSON stdin/stdout entrypoint for the DMS QML plugin; depends on Python 3 std lib."""

import datetime as dt
import json
import os
from pathlib import Path
import sys

from activity import record
from analytics import app_query, query, app_page, merge_preview
from catalog import catalog_page, source_page, update_metadata, merge_apps, undo_merge, suggestions, dismiss_suggestion, merged_groups
from group_management import update_group, remove_group_member
from snapshots import background_work
from store import archive_path, connect, ingest, parse_date, set_metadata
from keyboard_store import begin as keyboard_begin, delete_device as keyboard_delete, manage as keyboard_manage, record as keyboard_record
from keyboard_reports import query as keyboard_query
from pointing_store import catalog as pointing_catalog, manage as pointing_manage, record as pointing_record
from pointing_metrics import set_dpi
from pointing_reports import query as pointing_query
from screen_reports import query as screen_query
from screen_store import record as screen_record
from device_registry import manage as device_manage
from device_presence import observe as device_observe, catalog as device_catalog
from network_reports import manage_group as network_manage, query as network_query
from ai_reports import accounts as ai_manage, query as ai_query
from overview_reports import query as overview_query
from transfer import archive_status, backup, export_csv, restore, clear_archive


def execute(db, request):
    operation = request.get("operation")
    if operation == "ingest":
        return ingest(db, request)
    if operation == "record_activity":
        return record(db, request)
    if operation == "query":
        return query(db, request)
    if operation == "app_query":
        return app_query(db, request)
    if operation in ("device_add", "device_update", "device_merge", "device_separate", "device_delete"):
        return device_manage(db, request)
    operations = {"device_observe": device_observe, "device_catalog": device_catalog,"app_list": app_page, "catalog_list": catalog_page, "catalog_sources": source_page,
                  "catalog_update": update_metadata, "suggestions": suggestions, "dismiss_suggestion": dismiss_suggestion,
                  "merge_preview": merge_preview, "merge": merge_apps, "undo_merge": undo_merge, "merged_groups": merged_groups,
                  "update_group": update_group, "remove_group_member": remove_group_member,
                  "snapshot_work": background_work, "keyboard_begin": keyboard_begin,
                  "keyboard_record": keyboard_record, "keyboard_query": keyboard_query,
                  "keyboard_delete": keyboard_delete, "keyboard_rename": keyboard_manage, "keyboard_merge": keyboard_manage, "keyboard_unmerge": keyboard_manage,
                  "pointing_catalog": pointing_catalog, "pointing_record": pointing_record,
                  "pointing_query": pointing_query, "pointing_dpi": set_dpi,
                  "screen_record": screen_record, "screen_query": screen_query, "overview_query": overview_query,
                  "network_query": network_query, "network_group_save": network_manage, "network_group_remove": network_manage,
                  "ai_query": ai_query, "ai_accounts": ai_manage, "ai_account_save": ai_manage, "ai_account_delete": ai_manage,
                  "ai_period_save": ai_manage, "ai_period_delete": ai_manage, "ai_bill_save": ai_manage, "ai_bill_delete": ai_manage,
                  "pointing_rename": pointing_manage, "pointing_merge": pointing_manage, "pointing_unmerge": pointing_manage}
    if operation in operations:
        return operations[operation](db, request)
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
        return clear_archive(db, request.get("today", dt.date.today().isoformat()))
    if operation == "status":
        return {"request_token": request.get("request_token"), **archive_status(db)}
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
        print(f"Digital Activity: {error}", file=sys.stderr)
        print(json.dumps({"ok": False, "error": str(error)}))
        return 1


if __name__ == "__main__":
    sys.exit(main())
