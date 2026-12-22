"""Check keyboard collection receipts, scoped reports, merge reversibility and archive migration."""

from contextlib import closing
import json
from pathlib import Path
import sqlite3
import tempfile
from device_registry import HARDWARE_TABLES, TABLES as DEVICE_TABLES
from peripheral_backup import TABLES as PERIPHERAL_TABLES
import unittest
from unittest.mock import patch

from test_archive import connect, execute
from keyboard_store import HOLD_TABLES, REPEAT_TABLES, TABLES
import migrations


class KeyboardArchiveTests(unittest.TestCase):
    EARLIER = "2026-10-24"
    TODAY = "2026-10-25"
    SESSION = "a" * 32
    FIRST = "b" * 64
    SECOND = "c" * 64

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = Path(directory.name)
        self.path = self.folder / "archive.sqlite3"
        self.db = connect(self.path)
        self.addCleanup(self.db.close)

    def request(self, operation, **fields):
        return execute(self.db, {"operation": operation, "today": self.TODAY, **fields})

    def collector(self):
        self.request("keyboard_begin", session=self.SESSION)

    def batch(self, sequence=1, source=None, date=None, count=5, offset=3600, hour=2):
        return self.request("keyboard_record", session=self.SESSION, sequence=sequence, devices=[
            {"id": source or self.FIRST, "name": "Keyboard", "hours": [
                {"date": date or self.TODAY, "hour": hour, "utc_offset": offset,
                 "counts": {"30": count} if count else {}}
            ]}
        ])

    def report(self, **fields):
        return self.request("keyboard_query", **fields)

    def test_hourly_coverage_and_same_hour_on_daylight_saving_fallback(self):
        self.collector()
        self.batch(date=self.EARLIER, hour=23, count=0)
        self.batch(2, count=5, offset=7200)
        self.batch(3, count=3, offset=3600)
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM keyboard_hours").fetchone()[0], 3)
        self.assertEqual(self.report()["timeline"][2]["value"], 8)
        self.assertIsNone(self.report()["timeline"][1]["value"])
        self.assertEqual(self.report()["current"]["counts"], {30: 8})
        self.assertEqual(self.report()["previous"]["total"], 0)
        self.assertEqual(self.report()["delta"], {"value": 8, "percent": None})
        all_time = self.report(kind="all")
        self.assertEqual(all_time["current"]["average"], 4)
        self.assertIsNone(all_time["delta"])

    def test_source_selection_group_rename_and_unmerge_keep_original_rows(self):
        self.collector()
        self.batch()
        self.batch(2, self.SECOND, count=9)
        self.request("keyboard_rename", device=self.FIRST, name="Desk keyboard")
        group = self.request("keyboard_merge", members=[self.FIRST, self.SECOND], name="Pair")["selection"]
        self.assertEqual(self.report(device=group)["current"]["total"], 14)
        self.assertEqual(self.report(device=self.FIRST)["current"]["total"], 5)
        self.assertEqual(self.report(device=group)["current"]["observed_days"], 1)
        self.request("keyboard_rename", device=group, name="Office")
        self.assertEqual(self.report()["devices"][0]["name"], "Office")
        self.batch(3, count=2)
        self.request("keyboard_unmerge", device=group)
        self.assertEqual(self.report(device=self.FIRST)["current"]["total"], 7)
        self.assertEqual(self.report(device=self.SECOND)["current"]["total"], 9)
        self.assertEqual(self.report()["devices"][0]["name"], "Desk keyboard")

    def test_batch_replay_and_stale_batch_after_replacing_archive(self):
        with self.assertRaisesRegex(ValueError, "expired"):
            self.batch()
        self.collector()
        self.batch()
        self.collector()
        self.assertTrue(self.batch(count=800)["duplicate"])
        with self.assertRaisesRegex(ValueError, "Missing"):
            self.batch(3)
        self.assertEqual(self.report()["current"]["total"], 5)
        self.request("clear", confirm=True)
        with self.assertRaisesRegex(ValueError, "expired"):
            self.batch(2)
        self.assertIsNone(self.report()["current"]["total"])

    def test_malformed_batch_is_transactional(self):
        self.collector()
        valid = {"date": self.TODAY, "hour": 1, "utc_offset": 0, "counts": {"30": 15}}
        mouse = dict(valid, hour=2, counts={"272": 1})
        with self.assertRaisesRegex(ValueError, "Button"):
            self.request("keyboard_record", session=self.SESSION, sequence=1,
                         devices=[{"id": self.FIRST, "name": "Keyboard", "hours": [valid, mouse]}])
        self.assertEqual(self.report()["devices"], [])
        self.assertTrue(self.batch()["changed"])

    def test_v6_roundtrip_and_v3_backup_compatibility(self):
        self.collector()
        self.batch()
        self.request("record_activity", session="wellbeing-test", sequence=1,
                     activity=[{"date": self.TODAY, "apps": {"editor": {"openings": 3, "switches": 1}}}])
        path = self.folder / "v6.json"
        self.request("backup", path=str(path))
        payload = json.loads(path.read_text())
        self.assertEqual(payload["version"], 13)
        self.request("clear", confirm=True)
        self.request("restore", path=str(path), confirm=True)
        self.assertEqual(self.report()["current"]["total"], 5)
        self.assertEqual(self.request("query", metric="openings")["current"]["total"], 3)
        payload["version"] = 3
        del payload["keyboard"]
        path.write_text(json.dumps(payload))
        recovery = self.request("restore", path=str(path), confirm=True)["recovery_backup"]
        self.assertIsNone(self.report()["current"]["total"])
        self.assertEqual(self.request("query", metric="openings")["current"]["total"], 3)
        self.assertTrue(json.loads(Path(recovery).read_text())["keyboard"]["keyboard_counts"])

    def test_deleting_one_keyboard_removes_both_metrics_and_preserves_group_peer(self):
        self.collector()
        self.batch(count=4)
        self.batch(2, source=self.SECOND, count=6)
        self.request("keyboard_record", session=self.SESSION, sequence=3, devices=[
            {"id": self.FIRST, "name": "Keyboard", "hours": [
                {"date": self.TODAY, "hour": 2, "utc_offset": 3600, "counts": {}, "repeats": {"30": 8}},
            ]}
        ])
        self.request("keyboard_merge", members=[self.FIRST, self.SECOND], name="Pair")
        with self.assertRaisesRegex(ValueError, "confirmation"):
            self.request("keyboard_delete", device=self.FIRST)
        self.assertEqual(self.report(keyboard_metric="repeats")["current"]["total"], 8)
        self.request("keyboard_delete", device=self.FIRST, confirm=True)
        report = self.report()
        self.assertEqual(report["current"]["total"], 6)
        self.assertEqual([device["id"] for device in report["devices"]], [self.SECOND])
        self.assertIsNone(report["devices"][0]["group"])
        self.assertIsNone(self.report(keyboard_metric="repeats")["current"]["total"])

    def test_excluded_mouse_is_absent_from_catalog_and_totals(self):
        self.collector()
        self.batch(count=6)
        self.batch(2, source=self.SECOND, count=4)
        self.db.execute("UPDATE keyboard_sources SET name=?,alias=? WHERE id=?",
                        ("Built-in Keyboard", "AT Translated Set 2 keyboard", self.FIRST))
        self.db.commit()
        excluded = {"excluded_devices": [self.SECOND]}
        result = self.report(**excluded)
        self.assertEqual(result["current"]["total"], 6)
        self.assertEqual([(device["id"], device["name"]) for device in result["devices"]],
                         [(self.FIRST, "Built-in Keyboard")])
        self.assertIsNone(self.report(device=self.SECOND, **excluded)["current"]["total"])
        self.assertEqual(self.report()["current"]["total"], 10)
        self.request("keyboard_rename", device=self.FIRST, name="Laptop")
        self.assertEqual(self.report(**excluded)["devices"][0]["name"], "Laptop")

    def test_repeat_only_batch_replay_and_legacy_backup_coverage(self):
        self.collector()
        self.batch(date=self.EARLIER)
        request = {"session": self.SESSION, "sequence": 2, "devices": [
            {"id": self.FIRST, "name": "Keyboard", "hours": [
                {"date": self.TODAY, "hour": 2, "utc_offset": 0, "counts": {}, "repeats": {"30": 9}},
                {"date": self.TODAY, "hour": 3, "utc_offset": 0, "counts": {}, "repeats": {}},
            ]}
        ]}
        self.request("keyboard_record", **request)
        self.assertTrue(self.request("keyboard_record", **request)["duplicate"])
        self.assertEqual(self.report()["current"]["total"], 0)
        repeats = self.report(keyboard_metric="repeats")
        self.assertEqual(repeats["current"]["counts"], {30: 9})
        self.assertEqual(repeats["timeline"][3]["value"], 0)
        self.assertIsNone(repeats["previous"]["total"])
        path = self.folder / "repeat-backup.json"
        self.request("backup", path=str(path))
        self.request("clear", confirm=True)
        self.request("restore", path=str(path), confirm=True)
        self.assertEqual(self.report(keyboard_metric="repeats")["current"]["total"], 9)
        legacy = json.loads(path.read_text())
        legacy["version"] = 4
        for table in REPEAT_TABLES + HOLD_TABLES:
            del legacy["keyboard"][table]
        path.write_text(json.dumps(legacy))
        self.request("restore", path=str(path), confirm=True)
        self.assertIsNone(self.report(keyboard_metric="repeats")["current"]["total"])
        self.assertEqual(self.report(kind="all")["current"]["total"], 5)

    def test_holds_report_and_backup_keep_independent_coverage(self):
        self.collector()
        self.batch(date=self.EARLIER)
        self.request("keyboard_record", session=self.SESSION, sequence=2, devices=[
            {"id": self.FIRST, "name": "Keyboard", "hours": [
                {"date": self.TODAY, "hour": 2, "utc_offset": 0,
                 "counts": {"29": 1}, "repeats": {}, "holds": {"29": 1}},
            ]}
        ])
        holds = self.report(keyboard_metric="holds")
        self.assertEqual(holds["current"]["counts"], {29: 1})
        self.assertIsNone(holds["previous"]["total"])
        self.assertEqual(self.report(keyboard_metric="repeats")["current"]["total"], 0)
        path = self.folder / "holds-backup.json"
        self.request("backup", path=str(path))
        self.request("clear", confirm=True)
        self.request("restore", path=str(path), confirm=True)
        self.assertEqual(self.report(keyboard_metric="holds")["current"]["counts"], {29: 1})
        payload = json.loads(path.read_text())
        payload["version"] = 7
        for table in HARDWARE_TABLES:
            del payload["devices"][table]
        for table in HOLD_TABLES:
            del payload["keyboard"][table]
        path.write_text(json.dumps(payload))
        self.request("restore", path=str(path), confirm=True)
        self.assertIsNone(self.report(keyboard_metric="holds")["current"]["total"])
        self.assertEqual(self.report()["current"]["counts"], {29: 1})

    def test_schema_3_upgrade_is_recoverable_and_rolls_back(self):
        self.request("ingest", days=[{"date": self.TODAY, "active": 80, "apps": {"editor": 42}}])
        legacy = self.folder / "legacy.sqlite3"
        with closing(sqlite3.connect(legacy)) as old:
            self.db.backup(old)
            for table in ("screen_receipt", *reversed(PERIPHERAL_TABLES), *reversed(DEVICE_TABLES + HARDWARE_TABLES), "pointing_sources", "pointing_groups", "keyboard_receipt", *reversed(TABLES)):
                old.execute(f"DROP TABLE {table}")
            old.execute("PRAGMA user_version=3")
        with patch.object(migrations, "KEYBOARD_SCHEMA", (*migrations.KEYBOARD_SCHEMA, "invalid ddl")):
            with self.assertRaises(sqlite3.OperationalError):
                connect(legacy)
        with closing(sqlite3.connect(legacy)) as old:
            self.assertEqual(old.execute("PRAGMA user_version").fetchone()[0], 3)
            self.assertFalse(old.execute("SELECT 1 FROM sqlite_master WHERE name LIKE 'keyboard_%'").fetchone())
        with closing(connect(legacy)) as upgraded:
            self.assertEqual(upgraded.execute("PRAGMA integrity_check").fetchone()[0], "ok")
            self.assertEqual(upgraded.execute("SELECT active FROM days").fetchone()[0], 80)
        self.assertEqual({path.stat().st_mode & 0o777 for path in self.folder.glob("before-schema-14-*.sqlite3")}, {0o600})
