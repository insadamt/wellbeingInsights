"""Verify event coverage, retry, identity mapping and archive compatibility using isolated SQLite files."""
from contextlib import closing
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest

from test_archive import connect, execute
from keyboard_store import TABLES as KEYBOARD_TABLES
from device_registry import HARDWARE_TABLES, TABLES as DEVICE_TABLES
from peripheral_backup import TABLES as PERIPHERAL_TABLES


class ActivityTests(unittest.TestCase):
    TODAY = "2026-11-30"
    YESTERDAY = "2026-11-29"

    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.folder = Path(self.directory.name)
        self.path = self.folder / "archive.sqlite3"
        self.db = connect(self.path)
        self.addCleanup(self.db.close)

    def request(self, operation, **request):
        return execute(self.db, {"operation": operation, "today": self.TODAY, **request})

    def record(self, date, apps, series=1, session="one"):
        return self.request(
            "record_activity", session=session, sequence=series,
            activity=[{"date": date, "apps": {
                raw_id: {"openings": counts[0], "switches": counts[1]}
                for raw_id, counts in apps.items()
            }}],
        )

    def test_observed_zero_and_missing_days_are_distinct(self):
        self.request("ingest", days=[{"date": self.YESTERDAY, "active": 54, "apps": {"editor": 54}}])
        self.record(self.TODAY, {})
        report = self.request("query", metric="openings")
        self.assertEqual(report["current"]["total"], 0)
        self.assertEqual(report["current"]["observed_days"], 1)
        self.assertEqual(report["comparison"]["reason"], "no_previous_records")
        self.assertIsNone(report["total_delta"]["seconds"])
        report = self.request("query", metric="openings", kind="week", anchor=self.YESTERDAY)
        self.assertTrue(all(bucket["observed_days"] == 0 for bucket in report["chart"]))
        self.assertEqual(self.request("query", anchor=self.YESTERDAY)["current"]["total"], 54)

    def test_retry_and_previous_only_app(self):
        self.record(self.YESTERDAY, {"editor": (0, 3)})
        self.record(self.TODAY, {"browser": (1, 4)}, series=2)
        self.record(self.TODAY, {}, series=1, session="next-daemon")
        self.record(self.YESTERDAY, {"editor": (0, 3)})
        report = self.request("query", metric="switches")
        self.assertEqual(report["total_delta"]["seconds"], 1)
        self.assertEqual([(row["name"], row["seconds"], row["delta"]["seconds"]) for row in report["apps"]],
                         [("browser", 4, 4), ("editor", 0, -3)])
        result = self.request("app_list", metric="openings", search="browser", limit=1)
        self.assertEqual(result["apps"][0]["share"], 100)

    def test_merge_preview_source_report_backup_and_undo(self):
        self.record(self.YESTERDAY, {"editor": (2, 2)})
        self.record(self.TODAY, {"editor": (1, 2), "editor-beta": (3, 1)}, series=2)
        ids = ["editor", "editor-beta"]
        preview = self.request("merge_preview", app_ids=ids, metric="openings")
        self.assertEqual(preview["selected"]["current"]["total"], 4)
        self.assertEqual(preview["all_time"]["current"]["peak"]["active"], 4)
        group = self.request("merge", app_ids=ids, confirm=True)["app"]["canonical_id"]
        group_report = self.request("app_query", app_id=group, metric="switches", kind="all")
        self.assertEqual(group_report["current"]["total"], 5)
        self.assertEqual(group_report["current"]["active_days"], 2)
        self.assertEqual(group_report["current"]["peak"]["active"], 3)
        member = self.request("app_query", app_id=group, source_id="editor-beta", metric="openings")
        self.assertEqual(member["current"]["share"], 75)

        path = str(self.folder / "backup.json")
        self.request("backup", path=path)
        self.request("clear", confirm=True)
        self.assertEqual(self.request("query", metric="openings")["current"]["observed_days"], 0)
        self.request("restore", path=path, confirm=True)
        self.assertEqual(self.request("app_query", app_id=group, metric="switches", kind="all"), group_report)
        self.request("undo_merge", confirm=True)
        self.assertEqual(self.request("app_query", app_id="editor-beta", metric="switches")["current"]["total"], 1)

    def test_restore_v2_leaves_event_history_unknown(self):
        self.request("ingest", days=[{"date": self.TODAY, "active": 42, "apps": {"editor": 42}}])
        path = self.folder / "backup.json"
        self.request("backup", path=str(path))
        legacy = json.loads(path.read_text())
        legacy["version"] = 2
        legacy["metadata"]["checkpoint_batch"] = "legacy-checkpoint"
        del legacy["activity"]
        path.write_text(json.dumps(legacy))
        self.record(self.TODAY, {"editor": (2, 2)})
        self.request("restore", path=str(path), confirm=True)
        self.assertEqual(self.request("query")["current"]["total"], 42)
        self.assertEqual(self.request("query", metric="switches")["current"]["observed_days"], 0)

    def test_v2_sqlite_migration_keeps_usage_and_makes_private_recovery(self):
        self.request("ingest", days=[{"date": self.TODAY, "active": 60, "apps": {"editor": 58}}])
        old_path = self.folder / "schema-v2.sqlite3"
        with closing(sqlite3.connect(old_path)) as old_db:
            self.db.backup(old_db)
            for table in ("screen_receipt", *reversed(PERIPHERAL_TABLES), *reversed(DEVICE_TABLES + HARDWARE_TABLES), "pointing_sources", "pointing_groups", "keyboard_receipt", *reversed(KEYBOARD_TABLES)):
                old_db.execute(f"DROP TABLE {table}")
            old_db.executescript("DROP TABLE daily_activity; DROP TABLE activity_days; "
                                 "DROP TABLE activity_receipts; PRAGMA user_version=2;")
        migrated = connect(old_path)
        self.addCleanup(migrated.close)
        self.assertEqual(migrated.execute("PRAGMA user_version").fetchone()[0], 13)
        self.assertEqual(migrated.execute("SELECT seconds FROM daily_apps").fetchone()[0], 58)
        self.assertEqual(migrated.execute("SELECT COUNT(*) FROM activity_days").fetchone()[0], 0)
        recovery, = self.folder.glob("before-schema-13-*.sqlite3")
        self.assertEqual(recovery.stat().st_mode & 0o777, 0o600)
