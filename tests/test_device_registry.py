"""Exercise stable hardware, reversible ownership, and legacy SQLite or JSON migration."""

import json
from pathlib import Path
import sqlite3
import sys
import tempfile
import unittest
from contextlib import closing
from unittest.mock import patch
from uuid import UUID

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from device_registry import HARDWARE_TABLES
from peripheral_backup import TABLES as PERIPHERAL_TABLES
from main import execute
import migrations
from store import connect


class DeviceRegistryTests(unittest.TestCase):
    SESSION = "a" * 32
    USB = "1" * 64
    RADIO = "2" * 64
    MOUSE = "3" * 64
    OLD = "4" * 64
    OTHER_OLD = "5" * 64
    SAVED = "c" * 32
    OTHER_SAVED = "d" * 32
    TODAY = "2026-12-01"

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.path = Path(temporary.name) / "archive.sqlite3"
        self.db = connect(self.path)
        self.addCleanup(self.db.close)

    def request(self, operation, **fields):
        return execute(self.db, {"operation": operation, **fields})

    def detection(self, identity, transport="usb", kind="keyboard", previous=()):
        return {"id": identity, "name": "Same printed name", "kind": kind, "transport": transport,
                "sources": [identity] if kind == "keyboard" else [], "previous": list(previous)}

    def observe(self, sequence, connections, session=None):
        return self.request("device_observe", session=session or self.SESSION, sequence=sequence,
                            observed_at=f"{self.TODAY}T12:{sequence:02d}:00+00:00", connections=connections)

    def catalog(self):
        return self.request("device_catalog", session=self.SESSION)

    def saved(self, identity):
        return next(device for device in self.catalog()["devices"] if device["id"] == identity)

    def add(self, hardware, name):
        return self.request("device_add", hardware=hardware, session=self.SESSION, name=name)["selection"]

    def record(self, *devices):
        self.request("keyboard_begin", session=self.SESSION)
        self.request("keyboard_record", session=self.SESSION, sequence=1, devices=[
            {"id": source, "name": "Keyboard", "hours": [{"date": self.TODAY, "hour": 12,
              "utc_offset": 0, "counts": {"30": count}, "repeats": {"30": count * 2}, "holds": {"30": 1}}]}
            for source, count in devices])

    def total(self, device="", metric="presses"):
        return self.request("keyboard_query", device="device:" + device if device else "", today=self.TODAY,
                            keyboard_metric=metric)["current"]["total"]

    def members(self, *ids):
        return [{"id": identifier, "membership": self.saved(identifier)["membership"]} for identifier in ids]

    def seed_v8(self, filename, owners):
        self.record((self.OLD, 5), (self.OTHER_OLD, 7))
        old_path = self.path.with_name(filename)
        with closing(sqlite3.connect(old_path)) as old, old:
            self.db.backup(old)
            for table in ("screen_receipt", *reversed(PERIPHERAL_TABLES), *reversed(HARDWARE_TABLES)):
                old.execute(f"DROP TABLE {table}")
            for identifier in sorted(set(owners.values())):
                old.execute("INSERT INTO device_entities VALUES(?,?,'keyboard')", (identifier, "Legacy " + identifier[0]))
            for source, owner in owners.items():
                old.execute("INSERT INTO device_links VALUES('keyboard',?,?)", (source, owner))
            old.execute("PRAGMA user_version=8")
        return old_path

    def use_archive(self, path):
        self.db = connect(path)
        self.addCleanup(self.db.close)

    def test_unregistered_only_and_add_is_tied_to_current_connection(self):
        mouse = self.detection(self.MOUSE, kind="mouse")
        self.assertEqual(self.observe(1, [mouse])["approved"], [])
        self.assertEqual(self.catalog()["detections"], [dict(id=self.MOUSE, name="Same printed name", kind="mouse",
            transport="usb", status="connected", last_seen=f"{self.TODAY}T12:01:00+00:00")])
        self.observe(2, [])
        with self.assertRaisesRegex(ValueError, "no longer available"):
            self.add(self.MOUSE, "Mouse")
        self.observe(3, [mouse])
        with self.assertRaisesRegex(ValueError, "no longer available"):
            self.request("device_add", hardware=self.MOUSE, session="f" * 32, name="Mouse")
        identifier = self.add(self.MOUSE, "My mouse")
        self.assertEqual(UUID(identifier).version, 4)
        self.assertEqual(self.catalog()["detections"], [])
        with self.assertRaisesRegex(ValueError, "no longer available"):
            self.add(self.MOUSE, "Duplicate")
        self.observe(4, None)
        self.assertEqual(self.saved(identifier)["identities"][0]["status"], "unavailable")
        self.observe(5, [mouse])
        self.assertEqual(self.saved(identifier)["identities"][0]["status"], "connected")
        self.assertEqual(len(self.catalog()["devices"]), 1)

    def test_selected_type_routes_composite_input_under_one_saved_identity(self):
        detection = self.detection(self.RADIO, "bluetooth")
        detection["pointing_sources"] = [self.MOUSE]
        observed = self.observe(1, [detection])
        self.assertEqual(observed["approved"], [])
        self.assertEqual(observed["approved_pointers"], [])
        added = self.request("device_add", hardware=self.RADIO, session=self.SESSION,
                             name="Composite device", kind="keyboard")
        saved = added["selection"]
        self.assertEqual(added["approved"], [self.RADIO])
        self.assertEqual(added["approved_pointers"], [self.MOUSE])
        self.assertEqual(self.saved(saved)["kind"], "keyboard")
        self.record((self.RADIO, 5))
        self.request("keyboard_record", session=self.SESSION, sequence=2, devices=[], pointing=[
            {"id": self.MOUSE, "name": "Mouse", "kind": "mouse", "hours": [{
                "date": self.TODAY, "hour": 12, "utc_offset": 0, "counts": 800,
                "distance_observed": True, "contact_mm": 0, "buttons": {"272": 1}, "doubles": 0,
                "scroll": [1, 0, 0, 0], "active_ms": 100, "sessions": {},
            }]},
        ])

        def report():
            return self.request("keyboard_query", today=self.TODAY, session=self.SESSION, registered_only=True)

        def select(device_kind):
            return self.request("device_update", device=saved, membership=self.saved(saved)["membership"],
                                name="Composite device", kind=device_kind)

        self.assertEqual(report()["devices"][0]["status"], "connected")
        self.assertEqual(report()["current"]["total"], 5)
        self.assertIsNone(self.request("pointing_query", today=self.TODAY)["metrics"]["clicks"])
        changed = select("mouse")
        self.assertEqual(changed["approved"], [self.RADIO])
        self.assertEqual(changed["approved_pointers"], [self.MOUSE])
        self.assertEqual(report()["devices"], [])
        self.assertIsNone(report()["current"]["total"])
        self.assertEqual(self.saved(saved)["kind"], "mouse")
        self.assertEqual(self.total(saved), 5)
        self.request("pointing_dpi", hardware=self.RADIO, dpi=1600)
        pointing = self.request("pointing_query", today=self.TODAY, device=saved)
        self.assertEqual(pointing["metrics"]["clicks"], 1)
        self.assertAlmostEqual(pointing["metrics"]["distance"], 0.0127)
        self.assertEqual(pointing["settings"][0]["dpi"], 1600)

        backup = self.path.with_suffix(".json")
        self.request("backup", path=str(backup))
        self.request("restore", confirm=True, path=str(backup))
        self.assertEqual(self.saved(saved)["kind"], "mouse")
        self.observe(2, [])
        self.assertEqual(select("keyboard")["approved"], [])
        self.assertEqual(report()["devices"][0]["status"], "disconnected")
        detected_as_mouse = self.detection(self.RADIO, "bluetooth", kind="mouse")
        detected_as_mouse["alternate_keyboard"] = {"sources": [self.RADIO], "previous": []}
        detected_as_mouse["pointing_sources"] = [self.MOUSE]
        reconnected = self.observe(3, [detected_as_mouse])
        self.assertEqual(reconnected["approved"], [self.RADIO])
        self.assertEqual(reconnected["approved_pointers"], [self.MOUSE])
        self.assertEqual(report()["devices"][0]["status"], "connected")
        self.assertEqual(report()["current"]["total"], 5)
        self.assertEqual(select("mouse")["selection"], saved)
        pointing = self.request("pointing_query", today=self.TODAY, device=saved)
        self.assertEqual(pointing["metrics"]["clicks"], 1)
        self.assertEqual(pointing["settings"][0]["dpi"], 1600)
        self.assertEqual(self.catalog()["detections"], [])

    def test_merge_separate_and_rename_leave_each_activity_table_unchanged(self):
        self.observe(1, [self.detection(self.USB), self.detection(self.RADIO, "bluetooth")])
        usb, radio = self.add(self.USB, "USB keys"), self.add(self.RADIO, "Bluetooth keys")
        self.assertEqual({device["name"] for device in self.catalog()["devices"]}, {"USB keys", "Bluetooth keys"})
        self.record((self.USB, 5), (self.RADIO, 7))
        tables = ("keyboard_counts", "keyboard_repeats", "keyboard_holds")
        counts = lambda: [[tuple(row) for row in self.db.execute(f"SELECT * FROM {table} ORDER BY source")] for table in tables]
        original = counts()
        self.request("device_merge", members=self.members(usb, radio), name="Desk keyboard")
        self.assertEqual({item["transport"] for item in self.saved(usb)["identities"]}, {"usb", "bluetooth"})
        self.assertEqual(self.total(usb), 12)
        self.assertEqual(self.total(usb, "repeats"), 24)
        self.assertEqual(self.total(usb, "holds"), 2)
        self.assertEqual(counts(), original)
        self.request("device_separate", device=usb, hardware=self.RADIO, name="Radio keys",
                     membership=self.saved(usb)["membership"])
        self.assertEqual((self.total(usb), self.total(radio), self.total()), (5, 7, 12))
        self.request("device_merge", members=self.members(usb, radio), name="Desk keyboard")
        remainder = self.request("device_separate", device=usb, hardware=self.USB, name="USB returned",
                                 membership=self.saved(usb)["membership"])["selection"]
        self.assertNotEqual(remainder, usb)
        self.assertEqual((self.total(usb), self.total(remainder)), (5, 7))
        self.request("device_update", device=usb, membership=self.saved(usb)["membership"], name="Renamed keys")
        self.assertEqual(self.saved(usb)["name"], "Renamed keys")
        self.assertEqual(counts(), original)

    def test_merge_rejects_incompatible_devices_and_stale_membership_atomically(self):
        self.observe(1, [self.detection(self.USB), self.detection(self.RADIO, "bluetooth"), self.detection(self.MOUSE, kind="mouse")])
        usb, radio, mouse = self.add(self.USB, "USB"), self.add(self.RADIO, "Radio"), self.add(self.MOUSE, "Mouse")
        with self.assertRaisesRegex(ValueError, "same type"):
            self.request("device_merge", members=self.members(usb, mouse), name="Invalid")
        reviewed = self.members(usb, radio)
        self.request("device_merge", members=reviewed, name="Merged")
        with self.assertRaisesRegex(ValueError, "Review it again"):
            self.request("device_merge", members=reviewed, name="Stale")
        with self.assertRaisesRegex(ValueError, "Review it again"):
            self.request("device_separate", device=usb, hardware=self.USB, name="Stale", membership=reviewed[0]["membership"])
        self.assertEqual(len(self.saved(usb)["identities"]), 2)

    def test_delete_requires_review_and_readding_starts_without_history(self):
        self.observe(1, [self.detection(self.USB), self.detection(self.RADIO, "bluetooth"),
                         self.detection(self.MOUSE, kind="mouse")])
        usb, radio = self.add(self.USB, "USB"), self.add(self.RADIO, "Radio")
        mouse = self.add(self.MOUSE, "Keep this mouse")
        self.record((self.USB, 5), (self.RADIO, 7), (self.OLD, 3))
        reviewed = self.members(usb, radio)
        self.request("device_merge", members=reviewed, name="Merged")
        with self.assertRaisesRegex(ValueError, "Review it again"):
            self.request("device_delete", device=usb, membership=reviewed[0]["membership"], confirm=True)
        signature = self.saved(usb)["membership"]
        with self.assertRaisesRegex(ValueError, "explicit confirmation"):
            self.request("device_delete", device=usb, membership=signature)
        self.assertEqual(self.total(usb), 12)
        report = self.request("keyboard_query", today=self.TODAY, registered_only=True)
        self.assertEqual([item["id"] for item in report["devices"]], ["device:" + usb])
        self.assertEqual(report["current"]["total"], 12)
        result = self.request("device_delete", device=usb, membership=signature, confirm=True)
        self.assertEqual(result, {"selection": "", "approved": [], "approved_pointers": []})
        self.assertEqual([device["id"] for device in self.catalog()["devices"]], [mouse])
        self.assertEqual({device["id"] for device in self.catalog()["detections"]}, {self.USB, self.RADIO})
        self.assertEqual((self.total(), self.total(metric="repeats"), self.total(metric="holds")), (3, 6, 1))
        with self.assertRaisesRegex(ValueError, "session expired"):
            self.request("keyboard_record", session=self.SESSION, sequence=2, devices=[])
        replacement = self.add(self.USB, "New name")
        self.assertNotEqual(replacement, usb)
        self.assertIsNone(self.total(replacement))
        self.assertEqual(self.db.execute("PRAGMA foreign_key_check").fetchall(), [])

    def test_upgrade_reuses_exact_history_and_retains_unmatched_history(self):
        old = self.seed_v8("v8.sqlite3", {self.OLD: self.SAVED, self.OTHER_OLD: self.SAVED})
        with patch.object(migrations, "HARDWARE_SCHEMA", (*migrations.HARDWARE_SCHEMA, "invalid ddl")):
            with self.assertRaises(sqlite3.OperationalError):
                connect(old)
        with closing(sqlite3.connect(old)) as raw:
            self.assertEqual(raw.execute("PRAGMA user_version").fetchone()[0], 8)
            self.assertEqual(raw.execute("SELECT SUM(presses) FROM keyboard_counts").fetchone()[0], 12)
        self.use_archive(old)
        self.assertTrue(list(self.path.parent.glob("before-schema-14-*.sqlite3")))
        self.assertEqual(self.saved(self.SAVED)["identities"][0]["transport"], "unknown")
        result = self.observe(1, [self.detection(self.USB, previous=[self.OLD])])
        self.assertEqual(result["approved"], [self.USB])
        self.assertEqual(self.catalog()["detections"], [])
        device = self.saved(self.SAVED)
        self.assertEqual({row["transport"] for row in device["identities"]}, {"unknown", "usb"})
        self.assertEqual(self.total(self.SAVED), 12)
        self.request("device_separate", device=self.SAVED, hardware=self.USB, name="Identified", membership=device["membership"])
        self.assertEqual(self.total(), 12)
        totals = {device["name"]: self.total(device["id"]) for device in self.catalog()["devices"]}
        self.assertEqual(totals, {"Legacy c": 7, "Identified": 5})

    def test_migration_refuses_two_owners_for_one_model_and_one_source_for_two_models(self):
        self.use_archive(self.seed_v8("ambiguous.sqlite3", {self.OLD: self.SAVED, self.OTHER_OLD: self.OTHER_SAVED}))
        usb = self.detection(self.USB, previous=[self.OLD, self.OTHER_OLD])
        radio = self.detection(self.RADIO, "bluetooth", previous=[self.OLD, self.OTHER_OLD])
        self.assertEqual(self.observe(1, [usb])["approved"], [])
        self.assertEqual(self.observe(2, [usb, radio])["approved"], [])
        self.assertEqual(self.observe(3, [self.detection(self.RADIO, "bluetooth", previous=[self.OLD])])["approved"], [])
        self.assertEqual({device["id"] for device in self.catalog()["devices"]}, {self.SAVED, self.OTHER_SAVED})
        self.assertEqual((self.total(self.SAVED), self.total(self.OTHER_SAVED)), (5, 7))

    def test_backup_round_trip_preserves_membership_and_rejects_invalid_restore(self):
        self.observe(1, [self.detection(self.USB), self.detection(self.RADIO, "bluetooth")])
        usb, radio = self.add(self.USB, "USB keys"), self.add(self.RADIO, "Radio keys")
        self.record((self.USB, 5), (self.RADIO, 7))
        self.request("device_merge", members=self.members(usb, radio), name="Combined")
        path = self.path.with_suffix(".json")
        self.request("backup", path=str(path))
        payload = json.loads(path.read_text())
        self.assertEqual(payload["version"], 13)
        self.request("clear", confirm=True, today=self.TODAY)
        self.request("restore", confirm=True, path=str(path))
        self.assertEqual(self.saved(usb)["identities"][0]["status"], "unavailable")
        self.assertEqual(self.total(usb), 12)
        payload["devices"]["device_history"][0]["hardware"] = "0" * 64
        path.write_text(json.dumps(payload))
        with self.assertRaises(ValueError):
            self.request("restore", confirm=True, path=str(path))
        self.assertEqual(self.total(usb), 12)

    def test_restore_legacy_json_preserves_device_uuid_without_inferring_transport(self):
        self.use_archive(self.seed_v8("legacy-backup.sqlite3", {self.OLD: self.SAVED}))
        path = self.path.with_suffix(".json")
        self.request("backup", path=str(path))
        payload = json.loads(path.read_text())
        payload["version"] = 8
        for table in HARDWARE_TABLES:
            del payload["devices"][table]
        payload["devices"]["device_links"].append({"scope": "keyboard", "source": self.OLD, "device": self.SAVED})
        path.write_text(json.dumps(payload))
        self.request("restore", confirm=True, path=str(path))
        self.assertEqual(self.saved(self.SAVED)["identities"][0]["transport"], "unknown")
        self.assertEqual(self.total(self.SAVED), 5)

    def test_new_hardware_continues_a_saved_device(self):
        """On another computer, or over another connection, a device has a new identity and keeps its history."""
        self.observe(1, [self.detection(self.USB)])
        saved = self.add(self.USB, "Desk keyboard")
        self.record((self.USB, 5))
        self.observe(2, [self.detection(self.RADIO)])
        found = self.catalog()["detections"][0]
        result = self.request("device_add", hardware=found["id"], session=self.SESSION, name=found["name"], device=saved,
                              membership=self.saved(saved)["membership"])
        self.assertEqual((result["selection"], result["approved"]), (saved, [self.RADIO]))
        self.request("keyboard_record", session=self.SESSION, sequence=2, devices=[{"id": self.RADIO, "name": "Keyboard", "hours": [
            {"date": self.TODAY, "hour": 13, "utc_offset": 0, "counts": {"30": 7}}]}])
        self.assertEqual(self.total(saved), 12)
        self.assertEqual([device["name"] for device in self.catalog()["devices"]], ["Desk keyboard"])
        # Separating gives the new hardware an entry of its own, with what it recorded.
        rest = self.request("device_separate", device=saved, membership=self.saved(saved)["membership"], hardware=self.RADIO, name="Travel keyboard")["selection"]
        travel = next(device["id"] for device in self.catalog()["devices"] if device["name"] == "Travel keyboard")
        self.assertEqual((self.total(rest), self.total(travel)), (5, 7))

    def test_continuing_a_device_is_checked_like_any_other_change(self):
        self.observe(1, [self.detection(self.USB)])
        saved = self.add(self.USB, "Desk keyboard")
        self.observe(2, [self.detection(self.USB), self.detection(self.RADIO)])
        for wrong in ({"device": saved, "membership": "outdated"}, {"device": self.SAVED, "membership": ""}):
            with self.subTest(wrong), self.assertRaisesRegex(ValueError, "Review it again"):
                self.request("device_add", hardware=self.RADIO, session=self.SESSION, name="Keyboard", **wrong)
        with self.db as db:
            db.execute("UPDATE device_entities SET kind='screen' WHERE id=?", (saved,))
        with self.assertRaisesRegex(ValueError, "different activity"):
            self.request("device_add", hardware=self.RADIO, session=self.SESSION, name="Keyboard", device=saved, membership=self.saved(saved)["membership"])
        self.assertEqual(len(self.catalog()["detections"]), 1)

    def test_the_same_mouse_keeps_its_dpi_under_a_new_identity(self):
        def mouse(identity, label="Same printed name"):
            return {**self.detection(identity, kind="mouse"), "name": label, "pointing_sources": [identity]}

        def dpi():
            return dict(self.db.execute("SELECT hardware,dpi FROM pointing_dpi"))
        self.observe(1, [mouse(self.USB)])
        saved = self.add(self.USB, "Desk mouse")
        self.request("pointing_dpi", hardware=self.USB, dpi=1600)
        self.observe(2, [mouse(self.RADIO), mouse(self.OLD, "Another mouse")])
        for identity in (self.RADIO, self.OLD):
            self.request("device_add", hardware=identity, session=self.SESSION, name="Mouse", device=saved, membership=self.saved(saved)["membership"])
        self.assertEqual(dpi(), {self.USB: 1600, self.RADIO: 1600})
        # Two settings under one name leave open which one the next should get.
        self.request("pointing_dpi", hardware=self.RADIO, dpi=800)
        self.observe(3, [mouse(self.OTHER_OLD)])
        later = self.add(self.OTHER_OLD, "Spare")
        self.request("device_merge", name="Desk mouse", members=self.members(saved, later))
        self.assertNotIn(self.OTHER_OLD, dpi())
