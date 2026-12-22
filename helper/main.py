"""JSON stdin/stdout entrypoint for the DMS QML plugin; depends on Python 3 std lib.

A helper starts for every request, so it loads only the module that answers this one.
"""

import datetime as dt
from importlib import import_module
import json
import os
import sys

from store import archive_path, connect

# Operation: module and function that answer it.
OPERATIONS = {
    "ingest": ("store", "ingest"),
    "record_activity": ("activity", "record"),
    "query": ("analytics", "query"),
    "app_query": ("analytics", "app_query"),
    "app_list": ("analytics", "app_page"),
    "merge_preview": ("analytics", "merge_preview"),
    "catalog_list": ("catalog", "catalog_page"),
    "catalog_sources": ("catalog", "source_page"),
    "catalog_update": ("catalog", "update_metadata"),
    "suggestions": ("catalog", "suggestions"),
    "dismiss_suggestion": ("catalog", "dismiss_suggestion"),
    "merge": ("catalog", "merge_apps"),
    "undo_merge": ("catalog", "undo_merge"),
    "merged_groups": ("catalog", "merged_groups"),
    "update_group": ("group_management", "update_group"),
    "remove_group_member": ("group_management", "remove_group_member"),
    "snapshot_work": ("snapshots", "background_work"),
    "device_add": ("device_registry", "manage"),
    "device_update": ("device_registry", "manage"),
    "device_merge": ("device_registry", "manage"),
    "device_separate": ("device_registry", "manage"),
    "device_delete": ("device_registry", "manage"),
    "device_observe": ("device_presence", "observe"),
    "device_catalog": ("device_presence", "catalog"),
    "keyboard_begin": ("keyboard_store", "begin"),
    "keyboard_record": ("keyboard_store", "record"),
    "keyboard_query": ("keyboard_reports", "query"),
    "keyboard_delete": ("keyboard_store", "delete_device"),
    "keyboard_rename": ("keyboard_store", "manage"),
    "keyboard_merge": ("keyboard_store", "manage"),
    "keyboard_unmerge": ("keyboard_store", "manage"),
    "pointing_catalog": ("pointing_store", "catalog"),
    "pointing_record": ("pointing_store", "record"),
    "pointing_query": ("pointing_reports", "query"),
    "pointing_dpi": ("pointing_metrics", "set_dpi"),
    "pointing_rename": ("pointing_store", "manage"),
    "pointing_merge": ("pointing_store", "manage"),
    "pointing_unmerge": ("pointing_store", "manage"),
    "screen_record": ("screen_store", "record"),
    "screen_query": ("screen_reports", "query"),
    "overview_query": ("overview_reports", "query"),
    "network_query": ("network_reports", "query"),
    "network_group_save": ("network_reports", "manage_group"),
    "network_group_remove": ("network_reports", "manage_group"),
    "ai_query": ("ai_reports", "query"),
    "ai_accounts": ("ai_reports", "accounts"),
    "ai_account_save": ("ai_reports", "accounts"),
    "ai_account_delete": ("ai_reports", "accounts"),
    "ai_period_save": ("ai_reports", "accounts"),
    "ai_period_delete": ("ai_reports", "accounts"),
    "ai_bill_save": ("ai_reports", "accounts"),
    "ai_bill_delete": ("ai_reports", "accounts"),
    "backup": ("transfer", "backup"),
    "backup_check": ("transfer", "check"),
    "restore": ("transfer", "restore"),
    "copies_delete": ("safety_copies", "delete_older"),
    "export": ("transfer", "export_csv"),
}
CONFIRMED = {"restore": "Restoration requires explicit confirmation", "clear": "Deletion requires explicit confirmation",
             "copies_delete": "Deletion requires explicit confirmation"}


def execute(db, request):
    operation = request.get("operation")
    if operation in CONFIRMED and request.get("confirm") is not True:
        raise ValueError(CONFIRMED[operation])
    if operation in OPERATIONS:
        module, function = OPERATIONS[operation]
        return getattr(import_module(module), function)(db, request)
    if operation == "clear":
        return import_module("transfer").clear_archive(db, request.get("today", dt.date.today().isoformat()))
    if operation == "status":
        return {"request_token": request.get("request_token"), **import_module("transfer").archive_status(db)}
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
        print("Digital Activity:", error, f"({error.__cause__})" if error.__cause__ else "", file=sys.stderr)
        print(json.dumps({"ok": False, "error": str(error)}))
        return 1


if __name__ == "__main__":
    sys.exit(main())
