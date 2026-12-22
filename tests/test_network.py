"""Network V1 isolation, netlink parsing, counter continuity, and archive lifecycle tests."""

from dataclasses import replace
import datetime as dt
import json
from pathlib import Path
import sqlite3
import struct
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))

from main import execute
from network_client import Monitor
from network_linux import (
    Association, Link, WifiEvent, associated_bss, attr, link_snapshot, wifi_event,
    ATTR_BSS, ATTR_FRAME, ATTR_IFINDEX, ATTR_MAC, ATTR_STATUS_CODE, ASSOCIATE, BSS_ASSOCIATED,
    BSS_BSSID, BSS_INFORMATION_ELEMENTS, BSS_STATUS, CONNECT, GENL_HEADER, GET_SCAN, IFF_LOWER_UP, IFF_UP,
    IFLA_IFNAME, IFLA_LINK, IFLA_LINKINFO, IFLA_STATS64, LINK_HEADER, Netlink,
)
from network_record import InterfaceSample, Recorder, Stamp
from network_schema import TABLES
from store import connect


class NetworkArchiveTests(unittest.TestCase):
    DAY = "2026-12-03"
    WIRE = Link(2, "enp4s0", "ethernet", "device-2", True, True, (0, 0))
    TUNNEL = Link(3, "wg0", "wireguard", "boot-3", False, True, (0, 0))
    WIFI = Link(4, "wlp2s0", "wifi", "device-4", True, True, (0, 0))

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.path = Path(self.folder.name) / "archive.sqlite3"
        self.db = connect(self.path)
        self.addCleanup(self.db.close)
        self.recorder = Recorder(self.db)
        self.base = int(dt.datetime(2026, 12, 3, 12, tzinfo=dt.timezone.utc).timestamp()) * 1000

    def request(self, operation="network_query", **fields):
        return execute(self.db, {"operation": operation, "today": self.DAY, **fields})

    def frame(self, seconds, *interfaces, **flags):
        millis = seconds * 1000
        stamp = Stamp(self.base + millis, millis, flags.pop("sleep", 0), self.DAY, 12, 0)
        self.recorder.sample(stamp, {item.link.index: item for item in interfaces}, **flags)

    @staticmethod
    def sample(link, rx, tx, ssid=None, bssid=b"first", **flags):
        return InterfaceSample(replace(link, counters=(rx, tx)), Association(ssid, bssid) if ssid else None, **flags)

    def test_only_the_busiest_virtual_interfaces_are_listed(self):
        self.db.executemany("INSERT INTO network_interfaces(id,name,kind,physical) VALUES(?,?,?,?)",
                            [(f"{index:064x}", f"veth{index:03d}", "veth", 0) for index in range(60)] + [("f" * 64, "eth0", "ethernet", 1)])
        self.db.executemany("INSERT INTO network_interface_hours(interface_id,day,hour,rx,tx) VALUES(?,?,12,?,0)",
                            [(f"{index:064x}", self.DAY, index) for index in range(50)])
        self.db.commit()
        report = self.request(view="interfaces")
        names = [row["name"] for row in report["interfaces"]]
        self.assertEqual((names[0], names[1], len(names)), ("eth0", "veth049", 41), "physical first, then by traffic")
        self.assertEqual(report["omitted"], 20)
        quiet = self.request(view="interfaces", interface_id=f"{55:064x}")
        self.assertIn("veth055", [row["name"] for row in quiet["interfaces"]], "an opened interface is always listed")

    def stored(self, network=None):
        """Pieces of sessions as the recorder left them, and how many began with a connection it witnessed."""
        return tuple(self.db.execute("""SELECT COUNT(*),COALESCE(SUM(connected_here),0) FROM network_sessions
                                        WHERE ?1 IS NULL OR network_id=?1""", (network and network.hex(),)).fetchone())

    def test_global_uses_aligned_physical_counters_and_virtual_history_stays_separate(self):
        report = self.request()
        self.assertIsNone(report["current"]["rx"])
        self.assertTrue(all(bucket["rx"] is None for bucket in report["chart"]))
        self.frame(0, self.sample(self.WIRE, 400, 500), self.sample(self.WIFI, 600, 700),
                   self.sample(self.TUNNEL, 1000, 2000))
        self.frame(5, self.sample(self.WIRE, 450, 500), self.sample(self.WIFI, 600, 725),
                   self.sample(self.TUNNEL, 6000, 3000))
        self.frame(10, self.sample(self.WIRE, 450, 550), self.sample(self.WIFI, 675, 725),
                   self.sample(self.TUNNEL, 8000, 4000))
        report = self.request()
        self.assertEqual((report["current"]["rx"], report["current"]["tx"]), (125, 75))
        self.assertEqual((report["current"]["peak_rx"], report["current"]["peak_tx"]), (15, 10))
        self.assertEqual(report["current"]["observed_ms"], 10000)
        self.assertEqual(report["chart"][12]["rx"], 125)
        tunnel = next(row for row in self.request(view="interfaces")["interfaces"] if row["name"] == "wg0")
        self.assertEqual((tunnel["rx"], tunnel["tx"], tunnel["physical"]), (7000, 2000, 0))
        selected = self.request(view="interfaces", interface_id=tunnel["id"])
        self.assertEqual(selected["interface_id"], tunnel["id"])
        self.assertEqual(len(selected["chart"]), 24)
        self.assertEqual((selected["chart"][12]["rx"], selected["chart"][12]["tx"]), (7000, 2000))
        wifi = next(row for row in selected["interfaces"] if row["name"] == "wlp2s0")
        self.assertEqual(self.request(view="interfaces", interface_id=wifi["id"])["chart"][12]["rx"], 75)
        with self.assertRaises(ValueError):
            self.request(view="interfaces", interface_id="invalid")

    def test_zero_is_observed_and_previous_period_is_used(self):
        old = Stamp(self.base - 86_400_000, 0, 0, "2026-12-02", 12, 0)
        self.recorder.sample(old, {2: self.sample(self.WIRE, 0, 0)})
        self.recorder.sample(replace(old, wall=old.wall + 5000, steady=5000), {2: self.sample(self.WIRE, 500, 0)})
        self.frame(10, self.sample(self.WIRE, 500, 0))
        self.frame(15, self.sample(self.WIRE, 500, 0))
        result = self.request()
        self.assertEqual(result["delta_rx"], {"seconds": -500, "percent": -100})
        self.assertEqual(result["chart"][12]["rx"], 0)
        self.assertIsNone(result["chart"][13]["rx"])

    def test_network_comparisons_preserve_zero_and_missing_traffic(self):
        prior = Stamp(self.base - 86_400_000, 0, 0, "2026-12-02", 12, 0)
        start = {4: self.sample(self.WIFI, 0, 0, b"Home")}
        recorded = {4: self.sample(self.WIFI, 0, 10, b"Home")}
        self.recorder.sample(prior, start)
        self.recorder.sample(replace(prior, wall=prior.wall + 5000, steady=5000), recorded)
        self.frame(10, self.sample(self.WIFI, 0, 10, b"Home"))
        self.frame(15, self.sample(self.WIFI, 20, 10, b"Home"))
        for view, key in [("interfaces", "interfaces"), ("connections", "networks")]:
            entry = self.request(view=view)[key][0]
            self.assertEqual(entry["delta_rx"], {"seconds": 20, "percent": None})
            self.assertEqual(entry["delta_tx"], {"seconds": -10, "percent": -100})
            self.assertIsNone(self.request(kind="all", view=view)[key][0]["delta_rx"])

    def test_identical_ssids_and_roaming_share_identity_without_new_connection(self):
        self.frame(0, self.sample(self.WIFI, 50, 50, b"Cafe", connected=True))
        self.frame(5, self.sample(self.WIFI, 60, 70, b"Cafe", b"other"))
        self.frame(10, self.sample(self.WIFI, 70, 80, b"Other", connected=True))
        self.frame(15, self.sample(self.WIFI, 75, 84, b"Other"))
        self.frame(20, self.sample(self.WIFI, 80, 90, b"Cafe", connected=True))
        self.frame(25, self.sample(self.WIFI, 90, 100, b"Cafe"))
        result = self.request(view="history", scope="network", scope_id=b"Cafe".hex())
        self.assertEqual(result["summary"], {"sessions": 2, "average_ms": 5000, "longest_ms": 5000, "rx": 20, "tx": 30},
                         "another network in between separates two sessions, however short it was")
        self.assertEqual(self.stored(b"Cafe"), (2, 2))
        self.assertEqual(self.request()["current"]["rx"], 40)
        self.assertEqual(len(self.request(view="connections")["networks"]), 2)

    def test_group_changes_reclassify_historical_traffic_and_keep_members(self):
        self.frame(0, self.sample(self.WIFI, 0, 0, b"Home", connected=True))
        self.frame(5, self.sample(self.WIFI, 20, 20, b"Home"))
        self.frame(10, self.sample(self.WIFI, 30, 30, b"Upstairs", connected=True))
        self.frame(15, self.sample(self.WIFI, 60, 60, b"Upstairs"))
        members = [b"Home".hex(), b"Upstairs".hex()]
        group = self.request("network_group_save", name="House", icon="home", members=members)["group_id"]
        self.assertEqual(self.request()["rankings"][0]["id"], group)
        combined = self.request(view="history", scope="group", scope_id=group)
        self.assertEqual(combined["summary"]["rx"], 50)
        self.assertEqual({row["network_id"] for row in combined["sessions"]}, set(members))
        self.assertEqual(combined["groups"][0]["icon"], "home")
        with self.assertRaisesRegex(ValueError, "already belongs"):
            self.request("network_group_save", name="Overlap", icon="work", members=members)
        self.request("network_group_save", group_id=group, name="Building", icon="folder", members=members)
        self.assertEqual(self.request()["rankings"][0]["name"], "Building")
        self.request("network_group_remove", group_id=group)
        self.assertEqual({row["id"] for row in self.request()["rankings"]}, set(members))

    def test_counter_reset_replacement_rename_and_suspend_preserve_only_measured_bytes(self):
        self.frame(0, self.sample(self.WIFI, 100, 100, b"Home"))
        self.frame(5, self.sample(replace(self.WIFI, name="renamed"), 160, 120, b"Home"))
        self.frame(10, self.sample(self.WIFI, 1, 10, b"Home"))
        self.frame(15, self.sample(self.WIFI, 31, 30, b"Home"))
        replacement = replace(self.WIFI, identity="new-device")
        self.frame(20, self.sample(replacement, 900, 900, b"Home", replaced=True))
        self.frame(25, self.sample(replacement, 990, 990, b"Home"), sleep=60_000)
        self.frame(30, self.sample(replacement, 1000, 1000, b"Home"), sleep=60_000)
        self.assertEqual(self.request()["current"]["rx"], 100)
        result = self.request(view="history")
        self.assertEqual(result["summary"]["rx"], 100)
        self.assertEqual(self.stored(), (3, 0))
        self.assertEqual(result["summary"]["sessions"], 2, "a replaced adapter starts a session, a nap does not")
        self.assertEqual(result["summary"]["longest_ms"], 15000)
        self.assertEqual(len(self.request(view="interfaces")["interfaces"]), 2)

    def test_wifi_counts_observed_transitions_without_driver_connect_events(self):
        self.frame(0, self.sample(self.WIFI, 0, 0, b"Already connected"))
        self.frame(5, self.sample(self.WIFI, 10, 10))
        self.frame(10, self.sample(self.WIFI, 20, 20, b"Home"))
        self.frame(15, self.sample(self.WIFI, 30, 30, b"Home", bssid=b"roam"))
        self.frame(20, self.sample(self.WIFI, 40, 40, b"Work"))
        self.frame(25, self.sample(self.WIFI, 50, 50), state="wifi_unavailable")
        self.frame(30, self.sample(self.WIFI, 60, 60, b"Found after gap"))
        self.frame(35, self.sample(self.WIFI, 70, 70, b"Found after gap"), gap=True)
        self.assertEqual(self.request(view="history")["summary"]["sessions"], 4)
        self.assertEqual(self.stored(), (5, 2))
        for ssid, expected in [(b"Home", (1, 1)), (b"Work", (1, 1)), (b"Already connected", (1, 0)), (b"Found after gap", (2, 0))]:
            self.assertEqual(self.stored(ssid), expected)
            scope = self.request(view="history", scope="network", scope_id=ssid.hex())
            self.assertEqual(scope["summary"]["sessions"], 1)

    def test_midnight_splits_observed_session_duration_but_not_unknown_bytes(self):
        previous = Stamp(self.base + 43_198_000, 0, 0, self.DAY, 23, 0)
        subsequent = Stamp(self.base + 43_203_000, 5000, 0, "2026-12-04", 0, 0)
        self.recorder.sample(previous, {4: self.sample(self.WIFI, 1, 1, b"Home", connected=True)})
        self.recorder.sample(subsequent, {4: self.sample(self.WIFI, 100, 100, b"Home")})
        yesterday = self.request(view="history")["summary"]
        today = self.request(view="history", today="2026-12-04")["summary"]
        self.assertEqual((yesterday["longest_ms"], today["longest_ms"]), (2000, 3000))
        self.assertEqual(self.stored(), (1, 1))
        self.assertIsNone(today["rx"])
        self.assertIsNone(self.request(today="2026-12-04")["current"]["rx"])

    def test_history_separates_live_sessions_and_compares_the_same_scope(self):
        yesterday = Stamp(self.base - 86_400_000, 0, 0, "2026-12-02", 12, 0)
        self.recorder.sample(yesterday, {4: self.sample(self.WIFI, 0, 0, b"Home", connected=True)})
        self.recorder.sample(replace(yesterday, wall=yesterday.wall + 2000, steady=2000),
                             {4: self.sample(self.WIFI, 20, 5, b"Home")})
        self.frame(0, self.sample(self.WIFI, 100, 100, b"Home", connected=True), gap=True)
        self.frame(5, self.sample(self.WIFI, 140, 110, b"Home"))
        self.frame(10, self.sample(self.WIFI, 150, 120, b"Other", connected=True))
        self.frame(15, self.sample(self.WIFI, 180, 140, b"Other"))
        with patch("network_reports.time.time_ns", return_value=(self.base + 15000)*1_000_000):
            report = self.request(view="history")
            self.assertEqual(report["summary"]["sessions"], 2)
            self.assertEqual([row["name"] for row in report["current_sessions"]], ["Other"])
            self.assertEqual([row["name"] for row in report["sessions"]], ["Home"])
            self.assertEqual(report["timeline_count"], 1)
            self.assertEqual(report["comparisons"]["rx"], {"seconds": 50, "percent": 250})
            self.assertEqual(report["comparisons"]["sessions"]["seconds"], 1)
            scoped = self.request(view="history", scope="network", scope_id=b"Other".hex())
            self.assertEqual(scoped["sessions"], [])
            self.assertIsNone(scoped["comparisons"]["rx"])
            after = self.request(view="history", include_live=False, kind="all", history_sort="oldest")
            self.assertEqual(after["current_sessions"], [])
            self.assertEqual([row["start_day"] for row in after["sessions"]],
                             ["2026-12-02", "2026-12-03", "2026-12-03"])
            self.assertIsNone(after["comparisons"]["sessions"])

    def test_restart_and_archive_actions_never_reuse_unsaved_counter_baselines(self):
        self.frame(0, self.sample(self.WIFI, 0, 0, b"Home", connected=True))
        self.frame(5, self.sample(self.WIFI, 20, 20, b"Home"))
        self.recorder = Recorder(self.db)
        self.frame(10, self.sample(self.WIFI, 800, 800, b"Home"))
        self.frame(15, self.sample(self.WIFI, 810, 810, b"Home"))
        report = self.request(view="history")
        self.assertEqual((report["summary"]["rx"], report["summary"]["sessions"]), (30, 1))
        self.assertEqual(self.stored(), (2, 1))
        backup_path = Path(self.folder.name) / "backup.json"
        self.request("backup", path=str(backup_path))
        backup = json.loads(backup_path.read_text())
        self.assertNotIn("network_runtime", backup["network"])
        self.assertTrue(all(row[7] == 1 for row in backup["network"]["network_sessions"]))
        self.request("clear", confirm=True)
        self.frame(20, self.sample(self.WIFI, 5000, 5000, b"Home"))
        self.assertIsNone(self.request()["current"]["rx"])
        self.request("restore", path=str(backup_path), confirm=True)
        self.frame(25, self.sample(self.WIFI, 9000, 9000, b"Home"))
        self.assertEqual(self.request()["current"]["rx"], 30)
        self.assertEqual(self.stored()[1], 1)

    def test_pieces_of_one_stay_are_one_session(self):
        def piece(name, day, start, stop, received, ended=1):
            begin = self.base + start * 60_000
            self.db.execute("INSERT INTO network_sessions VALUES(?,?,?,?,?,?,?,?,0)",
                            (name, "i", "home" if received else "cafe", begin, self.base + stop * 60_000, day, self.DAY, ended))
            self.db.execute("INSERT INTO network_session_days VALUES(?,?,?,?,?)", (name, self.DAY, (stop - start) * 60_000, received, received))
        self.db.execute("INSERT INTO network_interfaces VALUES('i','wlan0','wifi',1)")
        self.db.executemany("INSERT INTO network_names VALUES(?,?)", [("home", "Home"), ("cafe", "Cafe")])
        piece("a", "2026-12-02", 0, 10, 5)
        piece("b", self.DAY, 11, 20, 7)
        piece("c", self.DAY, 25, 30, 1)
        piece("d", self.DAY, 30, 31, None)
        piece("e", self.DAY, 31, 40, 2)
        piece("f", self.DAY, 40, 50, 4, ended=0)
        self.db.commit()
        with patch("network_reports.runtime", return_value={"fresh": True, "state": "ready", "speed": None, "interfaces": {}}):
            report = self.request(view="history", history_sort="oldest")
        self.assertEqual([(row["id"], row["name"], row["duration_ms"] // 60_000, row["rx"]) for row in report["sessions"]],
                         [("a", "Home", 19, 12), ("c", "Home", 5, 1), ("d", "Cafe", 1, None)])
        self.assertEqual(report["sessions"][0]["start_day"], "2026-12-02", "it began when its first piece did")
        self.assertEqual([(row["id"], row["duration_ms"] // 60_000) for row in report["current_sessions"]], [("e", 19)])
        self.assertEqual((report["summary"]["sessions"], report["timeline_count"]), (4, 3))
        self.assertEqual(report["summary"]["longest_ms"], 19 * 60_000)

    def test_schema_ten_upgrade_legacy_backup_and_bad_network_restore(self):
        with self.db:
            for table in ("network_runtime", *reversed(TABLES)):
                self.db.execute(f"DROP TABLE {table}")
            self.db.execute("PRAGMA user_version=10")
        self.db.close()
        self.db = connect(self.path)
        self.addCleanup(self.db.close)
        self.assertEqual(self.db.execute("PRAGMA user_version").fetchone()[0], 14)
        recovery, = self.path.parent.glob("before-schema-14-*.sqlite3")
        with sqlite3.connect(recovery) as previous:
            self.assertEqual(previous.execute("PRAGMA user_version").fetchone()[0], 10)
        self.recorder = Recorder(self.db)
        self.frame(0, self.sample(self.WIFI, 0, 0, b"Home"))
        backup_path = Path(self.folder.name) / "backup.json"
        self.request("backup", path=str(backup_path))
        backup = json.loads(backup_path.read_text())
        backup["network"]["network_names"][0][1] = "Another SSID"
        backup_path.write_text(json.dumps(backup))
        with self.assertRaises(ValueError) as refused:
            self.request("restore", path=str(backup_path), confirm=True)
        self.assertIn("Network backup", str(refused.exception.__cause__))
        self.assertEqual(self.request(view="connections")["networks"][0]["name"], "Home")
        backup["version"] = 10
        del backup["network"]
        backup_path.write_text(json.dumps(backup))
        self.request("restore", path=str(backup_path), confirm=True)
        self.assertEqual(self.request(view="connections")["networks"], [])


class LinuxNetworkTests(unittest.TestCase):
    def test_rtnetlink_counter_offsets_and_virtual_classification(self):
        stats = attr(IFLA_STATS64, struct.pack("=QQQQ", 1, 2, 123456, 654321))
        with tempfile.TemporaryDirectory() as folder:
            sysfs = Path(folder)
            os_device = sysfs / "enp2s0" / "device"
            os_device.mkdir(parents=True)
            phys = LINK_HEADER.pack(0, 0, 1, 2, IFF_UP | IFF_LOWER_UP, 0) + attr(IFLA_IFNAME, b"enp2s0\0") + stats
            vlan = (LINK_HEADER.pack(0, 0, 1, 3, IFF_UP | IFF_LOWER_UP, 0) + attr(IFLA_IFNAME, b"enp2s0.20\0")
                    + attr(IFLA_LINK, struct.pack("=I", 2)) + attr(IFLA_LINKINFO, attr(1, b"vlan\0")) + stats)
            result = link_snapshot([phys, vlan], "boot", sysfs)
        self.assertEqual(result[2].counters, (123456, 654321))
        self.assertTrue(result[2].physical)
        self.assertFalse(result[3].physical)
        self.assertEqual(result[3].kind, "vlan")

    def test_nl80211_association_uses_only_associated_bss_and_raw_ssid(self):
        def bss(status, ssid, bssid):
            return GENL_HEADER.pack(GET_SCAN, 0, 0) + attr(ATTR_BSS, attr(BSS_STATUS, struct.pack("=I", status))
                + attr(BSS_BSSID, bssid) + attr(BSS_INFORMATION_ELEMENTS, bytes((0, len(ssid))) + ssid))
        records = [bss(0, b"Nearby", b"record"), bss(BSS_ASSOCIATED, b"Home\xff", b"active")]
        self.assertEqual(associated_bss(records), Association(b"Home\xff", b"active"))
        self.assertEqual(associated_bss(records + [bss(BSS_ASSOCIATED, b"Home\xff", b"multi!")]),
                         Association(b"Home\xff", None))
        self.assertIsNone(associated_bss(records + [bss(BSS_ASSOCIATED, b"Other", b"second")]))
        self.assertIsNone(associated_bss([bss(BSS_ASSOCIATED, b"\0\0", b"hidden")]))

    def test_failed_and_successful_connect_events_and_userspace_sme(self):
        index = attr(ATTR_IFINDEX, struct.pack("=I", 5))
        connect = GENL_HEADER.pack(CONNECT, 0, 0) + index + attr(ATTR_MAC, b"abcdef")
        self.assertIsNone(wifi_event(connect + attr(ATTR_STATUS_CODE, b"\x01\0")))
        self.assertEqual(wifi_event(connect + attr(ATTR_STATUS_CODE, b"\0\0")),
                         WifiEvent(5, "connect", b"abcdef", None))
        frame = bytes(16) + b"abcdef" + bytes(8)
        associate = GENL_HEADER.pack(ASSOCIATE, 0, 0) + index + attr(ATTR_FRAME, frame)
        self.assertEqual(wifi_event(associate), WifiEvent(5, "associate", b"abcdef", None))

    def test_event_receiver_has_nonblocking_empty_drain(self):
        netlink = Netlink.__new__(Netlink)
        netlink.socket = Mock()
        netlink.socket.recvmsg.side_effect = BlockingIOError
        self.assertEqual(list(netlink.events()), [])

    def test_disconnect_suppresses_stale_kernel_bss_until_reconnect(self):
        monitor = Monitor.__new__(Monitor)
        link = NetworkArchiveTests.WIFI
        old = Association(b"Home", b"old-ap")
        monitor.associations, monitor.disconnected = {4: old}, {}
        monitor.snapshot = lambda: ({4: link}, {4: old}, "ready")
        monitor.drain = lambda: (set(), set(), [], False)
        samples, _ = monitor.read(set(), set(), [WifiEvent(4, "disconnect", old.bssid, None)])
        self.assertTrue(samples[4].broke)
        self.assertIsNone(samples[4].association)
        repeated, _ = monitor.read(set(), set(), [])
        self.assertIsNone(repeated[4].association)
        reconnected, _ = monitor.read(set(), set(), [WifiEvent(4, "connect", old.bssid, None)])
        self.assertEqual(reconnected[4].association, old)
        self.assertTrue(reconnected[4].connected)

    def test_disconnect_during_initial_read_never_opens_stale_session(self):
        monitor = Monitor.__new__(Monitor)
        link = NetworkArchiveTests.WIFI
        cached = Association(b"Home", b"old-ap")
        monitor.associations, monitor.disconnected = {}, {}
        monitor.snapshot = lambda: ({4: link}, {4: cached}, "ready")
        monitor.drain = lambda: (set(), set(), [], False)
        samples, _ = monitor.read(set(), set(), [WifiEvent(4, "disconnect", cached.bssid, None)])
        self.assertIsNone(samples[4].association)


if __name__ == "__main__":
    unittest.main()
