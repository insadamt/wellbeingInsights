"""Exercise physical and virtual aggregate ingestion, coverage, grouping, and backup isolation."""

import datetime as dt
from dataclasses import replace
import math
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from test_archive import connect, execute
from screen_activity import Activity
from screen_client import Collector
from screen_geometry import Output, cell_at, identities, segment_cells
from peripheral_backup import TABLES as PERIPHERAL_TABLES


class PeripheralArchiveTests(unittest.TestCase):
    DATE = "2026-11-30"
    PREVIOUS = "2026-11-29"
    LEASE = "a" * 32
    DISPLAY_LEASE = "d" * 32
    MOUSE, TOUCHPAD, FIRST, SECOND = (letter * 64 for letter in "bcde")
    MOUSE_HW, PAD_HW = "e" * 32, "f" * 32

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.db = connect(self.root / "archive.sqlite3")
        self.addCleanup(self.db.close)

    def request(self, operation, **values):
        return execute(self.db, {"operation": operation, "today": self.DATE, "session": self.LEASE,
                                 "screen_session": self.DISPLAY_LEASE, **values})

    def save_devices(self):
        connections = [{"id": hardware, "name": name, "kind": kind, "transport": transport,
                        "sources": [], "previous": [], "pointing_sources": [source]}
                       for hardware, source, kind, name, transport in
                       ((self.MOUSE_HW, self.MOUSE, "mouse", "Test mouse", "usb"),
                        (self.PAD_HW, self.TOUCHPAD, "touchpad", "Test touchpad", "unknown"))]
        result = self.request("device_observe", sequence=1, observed_at=self.DATE + "T12:00:00+00:00",
                              connections=connections)
        self.assertEqual(result["approved_pointers"], [])
        mouse = self.request("device_add", hardware=self.MOUSE_HW, name="Mouse")
        touchpad = self.request("device_add", hardware=self.PAD_HW, name="Touchpad")
        self.assertEqual(touchpad["approved_pointers"], [self.MOUSE, self.TOUCHPAD])
        self.assertEqual(touchpad["approved"], [])
        return mouse["selection"], touchpad["selection"]

    def pointer_data(self):
        self.request("keyboard_begin")
        hour = {"date": self.DATE, "hour": 10, "utc_offset": 0, "buttons": {"272": 2, "284": 1},
                "doubles": 1, "counts": 800.0, "distance_observed": True, "contact_mm": 0,
                "scroll": [2.25, 1, 0, 0], "scroll_axes": [True, False],
                "active_ms": 8000, "sessions": {"1": 5000, "2": 3000}}
        devices = [{"id": self.MOUSE, "name": "Mouse", "kind": "mouse",
                    "hours": [hour, dict(hour, hour=11, buttons={}, doubles=0, counts=0, active_ms=2000,
                                         scroll=[0, 0, 0, 0], sessions={"2": 2000}),
                              dict(hour, date=self.PREVIOUS, buttons={"272": 1}, doubles=0,
                                   counts=400, active_ms=5000, sessions={"3": 5000})]},
                   {"id": self.TOUCHPAD, "name": "Touchpad", "kind": "touchpad",
                    "hours": [dict(hour, counts=0, contact_mm=15, buttons={}, doubles=0,
                                   scroll_axes=[True, True], scroll=[0, 0, 0.25, 0.5], sessions={"4": 8000})]}]
        return devices

    def test_pointer_receipt_dpi_recomputes_all_periods_and_types(self):
        mouse, pad = self.save_devices()
        devices = self.pointer_data()
        result = self.request("keyboard_record", sequence=1, devices=[], pointing=devices)
        self.assertTrue(result["pointing_changed"])
        self.assertEqual(self.request("keyboard_record", sequence=1, devices=[], pointing=devices), {"duplicate": True})
        self.assertEqual(self.request("keyboard_query")["current"]["total"], None)
        report = self.request("pointing_query", device=mouse)
        stats = report["metrics"]
        self.assertEqual(report["buttons"], {272: 2, 284: 1})
        self.assertEqual(report["button_delta"], {272: {"value": 1, "percent": 100.0},
                                                  284: {"value": 1, "percent": None}})
        self.assertEqual(self.request("pointing_query", device=pad)["button_delta"], {})
        self.assertEqual(stats["click_rate"], 18)
        self.assertEqual(stats["doubles"], 1)
        self.assertEqual(stats["sessions"], 2)
        self.assertEqual(stats["active"], 10)
        self.assertEqual(stats["average_session"], 5)
        self.assertEqual(stats["longest_session"], 5)
        self.assertIsNone(stats["left"])
        self.assertEqual(stats["up"], 2.25)
        self.assertAlmostEqual(stats["distance"], 0.0254)
        self.assertEqual(report["delta"]["clicks"]["value"], 2)
        self.assertIsNone(report["timeline"][3]["value"])
        self.assertEqual(report["timeline"][11]["value"], 0)
        self.request("pointing_dpi", hardware=self.MOUSE_HW, dpi=1600)
        for period in ("day", "week", "month", "year", "all", "custom"):
            report = self.request("pointing_query", device=mouse, kind=period, anchor=self.DATE,
                                  start=self.PREVIOUS, end=self.DATE, metric="distance")
            self.assertEqual(report["settings"][0]["dpi"], 1600)
            self.assertTrue(report["settings"][0]["configured"])
            self.assertAlmostEqual(report["metrics"]["distance"],
                                   0.0127 if period in ("day", "week") else 0.01905)
        stats = self.request("pointing_query", device_kind="touchpad")["metrics"]
        self.assertAlmostEqual(stats["distance"], 0.015)
        self.assertEqual(stats["right"], 0.5)
        self.assertEqual(self.request("pointing_query", device=pad)["settings"], [])

    def test_pointing_paces_today_and_trends_follow_the_device(self):
        mouse, pad = self.save_devices()
        self.request("keyboard_record", sequence=1, devices=[], pointing=self.pointer_data())
        early = self.request("pointing_query", device=mouse, now_hour=9)
        self.assertEqual(early["comparison_basis"], {"mode": "elapsed", "prior_start": self.PREVIOUS,
                                                     "prior_end": self.PREVIOUS, "until_hour": 9})
        self.assertIsNone(early["previous"]["clicks"])
        self.assertNotIn("clicks", early["delta"])
        paced = self.request("pointing_query", device=mouse, now_hour=10)
        self.assertEqual((paced["previous"]["clicks"], paced["delta"]["clicks"]["value"]), (1, 2))
        self.assertEqual(paced["button_delta"][272]["value"], 1)
        trend = paced["trend"]
        self.assertEqual([entry["end"] for entry in trend][-2:], [self.PREVIOUS, self.DATE])
        self.assertEqual([entry["values"]["clicks"] for entry in trend], [0] * 5 + [1, 3])
        self.assertEqual(trend[-1]["values"]["sessions"], paced["metrics"]["sessions"])
        self.assertEqual(set(trend[-1]["values"]), set(paced["metrics"]))
        pad_trend = self.request("pointing_query", device=pad)["trend"]
        self.assertEqual([entry["values"]["clicks"] for entry in pad_trend][-2:], [0, 0])
        self.assertEqual([entry["observed"] for entry in pad_trend][-2:], [False, True])

    def make_display_report(self):
        # The rotated panel has a 200 mm physical span for its 100 logical horizontal pixels.
        a = Output("41", "Panel A", "serial:A", 0, 0, 100, 100, 100, 100, 100, 100, 60, 1, 0, True, False)
        b = Output("42", "Panel B", "serial:B", 100, 0, 100, 100, 200, 200, 400, 200, 144, 2, 1, True, False)
        time = int(dt.datetime.fromisoformat(self.DATE + "T12:00:00").timestamp()) * 1000
        activity = Activity(wall_offset_ms=time)
        activity.advance(1_000_000)
        activity.snapshot(1_000_000, True, a.connector, (90, 50), {a.connector: a, b.connector: b})
        identifiers = [identifier for identifier, _ in activity.outputs.values()]
        activity.receive(2_000_000, ["M\t110\t50"])
        activity.receive(2_100_000, ["C\t128\t75"])
        activity.receive(2_200_000, ["F\t42"])
        activity.receive(3_000_000, ["A"])
        activity.receive(3_100_000, ["M\t150\t75"])
        activity.advance(4_000_000)
        return activity, identifiers, time / 1000

    def test_display_distance_crossing_focus_switch_click_and_round_trip(self):
        mouse, _ = self.save_devices()
        self.request("keyboard_record", sequence=1, devices=[], pointing=self.pointer_data())
        activity, (first, second), time = self.make_display_report()
        initial = activity.bundle(True)
        self.request("screen_record", session=self.DISPLAY_LEASE, sequence=1, observed_at=time, **initial)
        self.assertEqual(self.request("screen_record", session=self.DISPLAY_LEASE, sequence=1,
                                      observed_at=time, **initial), {"duplicate": True})
        first_report = self.request("screen_query", device=first)
        screen = self.request("screen_query", device=second, metric="metres", distribution="pixels")
        self.assertEqual(first_report["metrics"]["pixels"], 10)
        self.assertAlmostEqual(first_report["metrics"]["metres"], 0.01)
        self.assertAlmostEqual(screen["metrics"]["pixels"], 10 + math.hypot(18, 25) + 22)
        self.assertAlmostEqual(screen["metrics"]["metres"], 0.02 + math.hypot(.036, .1) + .044)
        self.assertEqual(screen["metrics"]["cursor_switches"], 1)
        self.assertEqual(screen["metrics"]["focus_switches"], 1)
        self.assertEqual(screen["metrics"]["connected"], 3)
        self.assertEqual(screen["metrics"]["focused"], 1.8)
        self.assertEqual(screen["metrics"]["active"], 1.8)
        self.assertEqual(screen["metrics"]["cursor"], 2)
        self.assertEqual(screen["metrics"]["clicks"], 1)
        self.assertEqual(screen["grid"]["click"][cell_at((.75, .72))], 1)
        self.assertAlmostEqual(sum(screen["grid"]["movement"]), screen["metrics"]["pixels"])
        self.assertEqual(sum(screen["grid"]["presence"]), 2)
        self.assertEqual(screen["distribution"][0]["value"], 10)
        self.assertEqual(screen["trend"][-1]["values"], screen["metrics"])
        self.assertEqual(screen["comparison_basis"]["mode"], "elapsed")
        self.assertEqual(self.request("pointing_query", device=mouse)["metrics"]["clicks"], 3)
        detected = self.request("device_catalog")["detections"]
        self.assertIn("A", [item.get("connector") for item in detected])
        first_device = self.request("device_add", hardware=first, name="Primary", kind="screen")["selection"]
        second_device = self.request("device_add", hardware=second, name="Second", kind="screen")["selection"]
        members = [{"id": first_device, "membership": first}, {"id": second_device, "membership": second}]
        self.request("device_merge", members=members, name="Merged displays")
        merged = self.request("screen_query", device=first_device)
        self.assertEqual(len(merged["screens"]), 2)
        self.assertEqual(merged["metrics"]["clicks"], 1)
        self.request("pointing_dpi", hardware=self.MOUSE_HW, dpi=1200)
        path = self.root / "backup.json"
        self.request("backup", path=str(path))
        self.request("clear", confirm=True)
        self.request("restore", path=str(path), confirm=True)
        restored = self.request("screen_query", device=first_device)
        self.assertEqual(restored["metrics"], merged["metrics"])
        self.assertTrue(all(item["status"] == "unavailable" for item in restored["screens"]))
        self.assertEqual(self.request("pointing_query", device=mouse)["settings"][0]["dpi"], 1200)
        catalog = self.request("device_catalog")["devices"]
        membership = next(item["membership"] for item in catalog if item["id"] == first_device)
        self.request("device_delete", device=first_device, membership=membership, confirm=True)
        self.assertIsNone(self.request("screen_query")["metrics"]["clicks"])
        self.assertEqual(self.request("pointing_query")["metrics"]["clicks"], 3)
        self.assertEqual(self.db.execute("PRAGMA foreign_key_check").fetchall(), [])

    def test_v9_migration_preserves_device_links_and_keyboard_activity(self):
        self.save_devices()
        keyboard = "f" * 64
        self.request("keyboard_begin")
        self.request("keyboard_record", sequence=1, devices=[{"id": keyboard, "name": "Keyboard", "hours": [
            {"date": self.DATE, "hour": 12, "utc_offset": 0, "counts": {"30": 17}}
        ]}])
        with self.db:
            for table in ("screen_receipt", *reversed(PERIPHERAL_TABLES)):
                self.db.execute(f"DROP TABLE {table}")
            self.db.execute("PRAGMA user_version=9")
        upgraded = connect(self.root / "archive.sqlite3")
        self.addCleanup(upgraded.close)
        self.assertEqual(upgraded.execute("PRAGMA foreign_key_check").fetchall(), [])
        self.assertEqual(execute(upgraded, {"operation": "keyboard_query", "today": self.DATE})["current"]["total"], 17)
        self.assertEqual(upgraded.execute("SELECT COUNT(*) FROM device_hardware WHERE device IS NOT NULL").fetchone()[0], 2)
        self.assertTrue(next(self.root.glob("before-schema-14-*")).is_file())

    def test_disconnected_unavailable_and_unknown_panel_dimensions(self):
        activity, (first, second), time = self.make_display_report()
        batch = activity.bundle(True)
        # A valid physical observation can have distance in pixels and no physical scale.
        unknown_index = list(activity.hour(4_000_000, first)).index("unknown_pixels") + 4
        for row in batch["hours"]:
            if row[0] == first:
                row[unknown_index] = row[unknown_index] + 1
        self.request("screen_record", session=self.DISPLAY_LEASE, sequence=1, observed_at=time, **batch)
        self.assertIsNone(self.request("screen_query", device=first)["metrics"]["metres"])
        activity.descriptions.pop(second)
        activity.outputs.pop("42")
        self.request("screen_record", session=self.DISPLAY_LEASE, sequence=2, observed_at=time, **activity.bundle(True))
        self.assertEqual(self.request("screen_query", device=second)["screens"][0]["status"], "disconnected")
        activity.pause()
        self.request("screen_record", session=self.DISPLAY_LEASE, sequence=3, observed_at=time, **activity.bundle(False))
        self.assertEqual(self.request("screen_query", device=first)["screens"][0]["status"], "unavailable")


class ScreenGeometryTests(unittest.TestCase):
    def test_stable_serial_reconnect_and_distinct_serialless_displays(self):
        a = Output("41", "Panel", "serial:123", 0, 0, 100, 100, 200, 200, 100, 100, 60, 2, 0, True, False)
        b = Output("42", "Panel", "serial:123", 0, 0, 100, 100, 200, 200, 100, 100, 60, 2, 0, True, False)
        self.assertEqual(identities({"41": a}, {})["41"][0], identities({"42": b}, {})["42"][0])
        values = identities({"41": a, "42": b}, identities({"41": a}, {}))
        self.assertNotEqual(values["41"][0], values["42"][0])
        first = replace(a, model_id="", port_model="make:model:one")
        newer = replace(a, model_id="", port_model="make:model:two")
        self.assertNotEqual(identities({"41": first}, {})["41"][0],
                            identities({"41": newer}, identities({"41": first}, {}))["41"][0])
        self.assertAlmostEqual(sum(share for _, share in segment_cells((0, 0), (1, 1))), 1)

    def test_screen_refresh_follows_live_interval_even_when_inventory_changes(self):
        messages = []
        with patch("screen_client.emit", messages.append), patch("screen_client.time.monotonic", return_value=100) as clock:
            collector = Collector()
            collector.control({"type": "set_interval", "seconds": 3})
            collector.activity.dirty = True
            collector.tick()
            collector.control({"type": "ack", "sequence": 1})

            collector.activity.dirty = True
            clock.return_value = 101
            collector.tick()
            self.assertEqual(len(messages), 1)
            self.assertEqual(collector.wait_seconds(), 2)

            collector.control({"type": "set_interval", "seconds": 1})
            collector.tick()
            self.assertEqual(len(messages), 1)
            clock.return_value = 102
            collector.tick()
            self.assertEqual([message["sequence"] for message in messages], [1, 2])

    def test_worker_replays_immutable_totals_until_ack_and_flushes_archive(self):
        collector = Collector()
        messages = []
        with patch("screen_client.emit", messages.append), patch("screen_client.time.monotonic", return_value=100):
            collector.activity.dirty = True
            collector.tick()
            collector.tick()
            self.assertEqual(len(messages), 1)
            collector.control({"type": "barrier"})
            collector.tick()
            self.assertEqual(len(messages), 1)
            collector.control({"type": "ack", "sequence": 1})
            collector.tick()
            self.assertEqual(messages[-1]["type"], "barrier")
