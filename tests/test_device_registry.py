"""Verify approval, reversible source assignments, observed connection timing, and schema-6 migration."""

from contextlib import closing
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch

from test_archive import connect, execute
from keyboard_store import HOLD_TABLES
from device_registry import TABLES
import schema


class DeviceRegistryTests(unittest.TestCase):
    SESSION = "a" * 32
    KEY = "b" * 64
    POINTER = "c" * 64
    CONNECTION = "d" * 64

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.path = Path(temporary.name) / "archive.sqlite3"
        self.db = connect(self.path)
        self.addCleanup(self.db.close)

    def request(self, operation, **fields):
        return execute(self.db, {"operation": operation, **fields})

    def sources(self):
        return [{"scope": "keyboard", "source": self.KEY}, {"scope": "pointing", "source": self.POINTER}]

    def snapshot(self, sequence=1, connections=True, session=None):
        interfaces = [dict(item, name="Gaming Mouse", kind="keyboard" if item["scope"] == "keyboard" else "mouse")
                      for item in self.sources()]
        devices = None if connections is None else ([{
            "id": self.CONNECTION, "parent": "e" * 64, "name": "Gaming Mouse", "transport": "usb",
            "interfaces": interfaces}] if connections else [])
        return self.request("device_observe", session=session or self.SESSION, sequence=sequence,
                            observed_at=f"2026-12-01T12:{sequence:02d}:00+00:00", connections=devices)

    def catalog(self):
        return self.request("device_catalog", session=self.SESSION)

    def test_pending_mouse_keyboard_interfaces_require_explicit_approval(self):
        self.assertEqual(self.snapshot()["approved"], [])
        mouse = self.request("device_add", sources=self.sources(), name="My mouse", kind="mouse")
        self.assertEqual(mouse["approved"], [])
        key = self.request("device_update", device=mouse["selection"], name="Keyboard", kind="keyboard")
        self.assertEqual(key["approved"], [self.KEY])
        self.assertEqual(self.request("device_update", device=mouse["selection"],
                                     name="My mouse", kind="mouse")["approved"], [])

    def test_adding_a_connection_cannot_reassign_saved_sources_or_add_an_offline_device(self):
        self.snapshot()
        saved = self.request("device_add", sources=self.sources()[:1], name="Saved", kind="keyboard")
        draft = {"connection": self.CONNECTION, "sources": self.sources(), "name": "New", "kind": "mouse"}
        with self.assertRaisesRegex(ValueError, "Device changed"):
            self.request("device_add", **draft)
        draft["sources"] = self.sources()[1:]
        self.snapshot(2, False)
        with self.assertRaisesRegex(ValueError, "Device changed"):
            self.request("device_add", **draft)
        self.snapshot(3)
        added = self.request("device_add", **draft)
        self.assertNotEqual(added["selection"], saved["selection"])
        self.assertEqual(added["approved"], [self.KEY])
        with self.assertRaisesRegex(ValueError, "Device changed"):
            self.request("device_add", **draft)
        self.assertEqual({device["name"] for device in self.catalog()["devices"]}, {"Saved", "New"})

    def test_merge_and_separate_preserve_source_history(self):
        self.snapshot()
        self.request("keyboard_begin", session=self.SESSION)
        self.request("keyboard_record", session=self.SESSION, sequence=1, devices=[
            {"id": self.KEY, "name": "Gaming Mouse", "hours": [
                {"date": "2026-12-01", "hour": 12, "utc_offset": 0, "counts": {"30": 5}}]}])
        keyboard = self.request("device_add", sources=self.sources()[:1], name="Keys", kind="keyboard")["selection"]
        mouse = self.request("device_add", sources=self.sources()[1:], name="Mouse", kind="mouse")["selection"]
        self.request("device_merge", members=[mouse, keyboard], name="One mouse")
        self.assertEqual(self.catalog()["approved"], [])
        split = self.request("device_separate", device=mouse, sources=self.sources()[:1],
                             name="Keys again", kind="keyboard")
        self.assertEqual(split["approved"], [self.KEY])
        report = self.request("keyboard_query", device="device:" + split["selection"], today="2026-12-01")
        self.assertEqual(report["current"]["total"], 5)
        self.assertEqual(self.db.execute("SELECT SUM(presses) FROM keyboard_counts").fetchone()[0], 5)

    def test_observation_gaps_never_invent_disconnect_or_original_connection_time(self):
        self.snapshot()
        first = self.catalog()["connections"][0]
        self.assertEqual(first["uncertain"], 1)
        self.snapshot(2)
        self.assertEqual(self.catalog()["connections"][0]["detected_since"], first["detected_since"])
        self.snapshot(3, None)
        self.assertEqual(self.catalog()["connections"][0]["status"], "unavailable")
        self.snapshot(4)
        self.assertEqual(self.catalog()["connections"][0]["uncertain"], 1)
        self.snapshot(5, False)
        self.assertEqual(self.catalog()["connections"][0]["status"], "disconnected")
        self.snapshot(6)
        connected = self.catalog()["connections"][0]
        self.assertEqual(connected["uncertain"], 0)
        self.assertEqual(connected["last_connected"], "2026-12-01T12:06:00+00:00")
        self.snapshot(7, None)
        self.snapshot(8, session="f" * 32)
        self.assertEqual(self.catalog()["connections"][0]["status"], "unavailable")

    def test_v7_backup_preserves_assignments_and_invalid_restore_is_atomic(self):
        self.snapshot()
        self.request("device_add", sources=self.sources(), name="Mouse", kind="mouse")
        path = self.path.with_suffix(".json")
        self.request("backup", path=str(path))
        payload = json.loads(path.read_text())
        self.assertEqual(payload["version"], 8)
        self.request("clear", confirm=True, today="2026-12-01")
        self.request("restore", confirm=True, path=str(path))
        self.assertEqual(self.catalog()["devices"][0]["name"], "Mouse")
        self.assertEqual(self.catalog()["connections"][0]["status"], "unavailable")
        payload["devices"]["device_links"][0]["device"] = "0" * 32
        path.write_text(json.dumps(payload))
        with self.assertRaises(ValueError):
            self.request("restore", confirm=True, path=str(path))
        self.assertEqual(self.catalog()["devices"][0]["name"], "Mouse")

    def test_explicit_dongle_mode_survives_inventory_refresh_and_backup(self):
        self.snapshot()
        added = self.request("device_add", sources=self.sources(), name="Mouse", kind="mouse",
                             connection=self.CONNECTION)["selection"]
        self.request("device_update", device=added, connection=self.CONNECTION, connection_mode="dongle")
        self.snapshot(2)
        self.assertEqual(self.catalog()["connections"][0]["transport"], "dongle")
        with self.assertRaises(ValueError):
            self.request("device_assign", sources=self.sources(), device="0" * 32)
        self.assertEqual(self.catalog()["devices"][0]["name"], "Mouse")
        self.request("device_update", device=added, connection=self.CONNECTION, connection_mode="")
        self.assertEqual(self.catalog()["connections"][0]["transport"], "usb")

    def test_legacy_approval_and_migration_rollback(self):
        self.request("keyboard_begin", session=self.SESSION)
        self.request("keyboard_record", session=self.SESSION, sequence=1,
                     devices=[{"id": self.KEY, "name": "Saved keyboard", "hours": []}])
        legacy = self.path.with_name("legacy.sqlite3")
        with closing(sqlite3.connect(legacy)) as old:
            self.db.backup(old)
            for table in reversed(TABLES + HOLD_TABLES):
                old.execute(f"DROP TABLE {table}")
            old.execute("PRAGMA user_version=6")
        with patch.object(schema, "DEVICE_SCHEMA", (*schema.DEVICE_SCHEMA, "invalid ddl")):
            with self.assertRaises(sqlite3.OperationalError):
                connect(legacy)
        with closing(sqlite3.connect(legacy)) as old:
            self.assertEqual(old.execute("PRAGMA user_version").fetchone()[0], 6)
        with closing(connect(legacy)) as upgraded:
            result = execute(upgraded, {"operation": "device_catalog"})
            self.assertEqual(result["approved"], [self.KEY])
            self.assertEqual(result["devices"][0]["name"], "Saved keyboard")
            connection = dict(id=self.CONNECTION,parent="e"*64,name="Saved keyboard",transport="usb",
                interfaces=[dict(scope="keyboard",source=source,name="Keys",kind="keyboard",legacy_source=self.KEY)
                            for source in ("1"*64,"2"*64)])
            reply = execute(upgraded, dict(operation="device_observe",session=self.SESSION,sequence=1,
                observed_at="2026-12-01T12:00:00+00:00",connections=[connection]))
            self.assertEqual(set(reply["approved"]), {self.KEY, "1"*64, "2"*64})
            connection["interfaces"].append(dict(scope="keyboard",source="3"*64,name="New source",
                                                kind="keyboard",legacy_source=self.KEY))
            reply = execute(upgraded, dict(operation="device_observe",session=self.SESSION,sequence=2,
                observed_at="2026-12-01T12:01:00+00:00",connections=[connection]))
            self.assertNotIn("3"*64, reply["approved"])
        self.assertTrue(list(legacy.parent.glob("before-schema-8-*.sqlite3")))
