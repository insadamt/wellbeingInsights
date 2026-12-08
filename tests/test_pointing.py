"""Exercise pointing identities, reversible grouping, and migrations through the archive entry point."""

from contextlib import closing
import json
from pathlib import Path
import sqlite3
import tempfile
from device_registry import HARDWARE_TABLES, TABLES as DEVICE_TABLES
from peripheral_backup import TABLES as PERIPHERAL_TABLES
import unittest

from test_archive import connect, execute
from keyboard_store import HOLD_TABLES


class PointingArchiveTests(unittest.TestCase):
    MOUSE = {"id": "a" * 64, "kind": "mouse", "name": "USB Mouse"}
    TOUCHPAD = {"id": "b" * 64, "kind": "touchpad", "name": "Touchpad"}

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "archive.sqlite3"
        self.db = connect(self.path)
        self.addCleanup(self.db.close)

    def request(self, operation, **values):
        return execute(self.db, {"operation": operation, **values})

    def catalog(self):
        return self.request("pointing_catalog")["devices"]

    def test_reconnect_retains_members_and_labels_until_unmerged(self):
        mouse, touchpad = self.MOUSE["id"], self.TOUCHPAD["id"]
        self.assertTrue(self.request("pointing_record", devices=[self.MOUSE, self.TOUCHPAD])["changed"])
        self.assertFalse(self.request("pointing_record", devices=[self.MOUSE])["changed"])
        self.request("pointing_rename", name="Travel mouse", device=mouse)
        group = self.request("pointing_merge", members=[mouse, touchpad], name="Desk")["selection"]
        self.request("pointing_record", devices=[dict(self.MOUSE, name="New hardware label")])
        self.assertEqual(self.catalog()[0]["members"], [touchpad, mouse])
        self.request("pointing_rename", device=group, name="Desktop controls")
        self.assertEqual(self.catalog()[0]["name"], "Desktop controls")
        self.request("pointing_unmerge", device=group)
        self.assertEqual({item["id"]: (item["name"], item["kind"]) for item in self.catalog()},
                         {mouse: ("Travel mouse", "mouse"), touchpad: ("Touchpad", "touchpad")})
        with self.assertRaises(ValueError):
            self.request("keyboard_merge", members=[mouse, touchpad], name="Wrong catalog")

    def test_v6_backups_restore_device_identity_and_v5_backups_remain_accepted(self):
        self.request("pointing_record", devices=[self.MOUSE, self.TOUCHPAD])
        self.request("pointing_merge", members=[self.MOUSE["id"], self.TOUCHPAD["id"]], name="Desk")
        expected = self.catalog()
        file = self.path.with_suffix(".json")
        self.request("backup", path=str(file))
        self.request("clear", confirm=True)
        self.assertEqual(self.catalog(), [])
        self.request("restore", path=str(file), confirm=True)
        self.assertEqual(self.catalog(), expected)

        payload = json.loads(file.read_text())
        payload["version"] = 5
        del payload["pointing"]
        del payload["keyboard"]["keyboard_hold_hours"]
        del payload["keyboard"]["keyboard_holds"]
        file.write_text(json.dumps(payload))
        self.request("restore", path=str(file), confirm=True)
        self.assertEqual(self.catalog(), [])

    def test_v5_upgrade_preserves_keyboard_identity_and_creates_pointing_catalog(self):
        self.request("keyboard_begin", session="c" * 32)
        self.request("keyboard_record", session="c" * 32, sequence=1,
                     devices=[{"id": "d" * 64, "name": "Keyboard", "hours": []}])
        legacy = self.path.with_name("legacy.sqlite3")
        with closing(sqlite3.connect(legacy)) as old:
            self.db.backup(old)
            for table in ("screen_receipt", *reversed(PERIPHERAL_TABLES), *reversed(DEVICE_TABLES + HARDWARE_TABLES + HOLD_TABLES)):
                old.execute(f"DROP TABLE {table}")
            old.executescript("DROP TABLE pointing_sources; DROP TABLE pointing_groups; PRAGMA user_version=5;")
        with closing(connect(legacy)) as upgraded:
            self.assertEqual(upgraded.execute("PRAGMA user_version").fetchone()[0], 12)
            self.assertEqual(upgraded.execute("SELECT id FROM keyboard_sources").fetchone()[0], "d" * 64)
            self.assertEqual(execute(upgraded, {"operation": "pointing_catalog"})["devices"], [])
