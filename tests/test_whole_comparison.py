"""Comparing a running period with all of the one before, as chosen in the settings, instead of with the same stretch of it.

Why: a running total starts below a finished one, which is "not there yet" and not "less". Such changes are marked open, so
the badge stays neutral until the total is passed; averages can fall at any time and are never marked. Finished periods and
partly recorded ones keep their rules. Depends on temporary archives only.
"""

import datetime as dt
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from main import execute
from pacing import comparison_basis, hour_cut, marked, whole_before
from periods import periods
from store import connect, ingest

DATE = dt.date.fromisoformat


def basis_for(selection, today="2026-12-22", hourly=True, recorded_from=None):
    today = DATE(today)
    return comparison_basis(*periods(selection, today, "2000-01-01"), today, 10, hourly, recorded_from, whole=True)


class Rules(unittest.TestCase):
    def test_a_running_period_meets_all_of_the_one_before(self):
        for kind, start, end in (("day", "2026-12-21", "2026-12-21"), ("week", "2026-12-14", "2026-12-20"),
                                 ("month", "2026-11-01", "2026-11-30"), ("year", "2025-01-01", "2025-12-31")):
            for hourly in (True, False):
                basis = basis_for({"kind": kind, "anchor": "2026-12-22", "first_day": 1}, hourly=hourly)
                self.assertEqual((basis.mode, str(basis.start), str(basis.end), hour_cut(basis)), ("whole", start, end, ""), kind)
                self.assertTrue(basis.payload()["whole"])

    def test_finished_custom_and_all_time_periods_stay_as_they_are(self):
        for selection, mode in (({"kind": "month", "anchor": "2026-11-05"}, "full"), ({"kind": "all"}, "none"),
                                ({"kind": "custom", "start": "2026-12-20", "end": "2026-12-22"}, "full")):
            basis = basis_for(selection)
            self.assertEqual((basis.mode, basis.whole, "whole" in basis.payload()), (mode, False, False))

    def test_a_partly_recorded_period_still_gets_no_percentage(self):
        basis = basis_for({"kind": "month", "anchor": "2026-12-22"}, recorded_from="2026-11-12")
        self.assertEqual((basis.mode, str(basis.end)), ("uneven", "2026-11-30"))
        self.assertTrue(basis.payload()["running"], "it is still called last month")

    def test_only_a_total_that_is_not_there_yet_is_open(self):
        self.assertEqual(marked({"seconds": -5, "percent": -50}, True), {"seconds": -5, "percent": -50, "open": True})
        self.assertEqual(marked({"value": -5, "percent": -50}, True)["open"], True)
        for change, whole in (({"seconds": 5, "percent": 50}, True), ({"seconds": 0, "percent": 0}, True),
                              ({"seconds": None, "percent": None}, True), ({"seconds": -5, "percent": -50}, False), (None, True)):
            self.assertEqual(marked(change, whole), change)

    def test_the_choice_is_checked(self):
        self.assertEqual([whole_before({}), whole_before({"compare": "point"}), whole_before({"compare": "whole"})], [False, False, True])
        with self.assertRaises(ValueError):
            whole_before({"compare": "half"})


class Reports(unittest.TestCase):
    TODAY = "2026-12-22"

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.db = connect(Path(self.folder.name) / "archive.sqlite3")
        self.addCleanup(self.db.close)

    def ask(self, operation, **fields):
        return execute(self.db, {"operation": operation, "today": self.TODAY, "anchor": self.TODAY, "now_hour": 10, "first_day": 1,
                                 "compare": "whole", **fields})

    def test_screen_time_and_apps(self):
        day = lambda date, active: {"date": date, "active": active, "apps": {"editor": active}}
        ingest(self.db, {"today": self.TODAY, "days": [day("2026-12-14", 300), day("2026-12-15", 100), day("2026-12-20", 600), day(self.TODAY, 500)]})
        week = self.ask("query", kind="week")
        self.assertEqual((week["comparison_basis"]["mode"], week["previous"]["total"]), ("whole", 1000))
        self.assertEqual(week["total_delta"], {"seconds": -500, "percent": -50, "open": True})
        self.assertEqual(week["app_usage_delta"]["open"], True)
        self.assertEqual(week["apps"][0]["delta"], {"seconds": -500, "percent": -50, "open": True})
        self.assertNotIn("open", week["average_delta"], "an average can really be lower")
        point = self.ask("query", kind="week", compare="point")
        self.assertEqual((point["comparison_basis"]["mode"], point["total_delta"]["percent"]), ("elapsed", 25))
        ingest(self.db, {"today": self.TODAY, "days": [day(self.TODAY, 1500)]})
        self.assertEqual(self.ask("query", kind="week")["total_delta"], {"seconds": 500, "percent": 50}, "passed, so it is more")

    def test_a_running_day_compares_apps_too_and_the_live_report_does_not_pace(self):
        for minute, active in ((540, 600), (570, 2400), (900, 9000)):
            ingest(self.db, {"today": "2026-12-21", "now_minute": minute, "days": [{"date": "2026-12-21", "active": active, "apps": {"editor": active}}]})
        ingest(self.db, {"today": self.TODAY, "now_minute": 555, "days": [{"date": self.TODAY, "active": 900, "apps": {"editor": 900}}]})
        report = self.ask("query", kind="day", now_minute=555, live_basis=True)
        self.assertEqual((report["comparison_basis"]["mode"], report["previous"]["total"], report["total_delta"]["percent"]), ("whole", 9000, -90))
        self.assertEqual(report["apps"][0]["delta"]["percent"], -90)
        self.assertEqual(report["live_basis"]["pace"], [])
        self.assertTrue(self.ask("query", kind="day", now_minute=555, live_basis=True, compare="point")["live_basis"]["pace"])

    def test_ai_and_the_overview(self):
        for day, tokens in (("2026-10-30", 5), ("2026-11-05", 100), ("2026-11-28", 300), ("2026-12-05", 50)):
            self.db.execute("""INSERT INTO ai_records(provider,kind,key,file_key,session_key,session_kind,scope,rank,ts_ms,day,hour,
                model,client,effort,input,cache_read,cache_write,output,reasoning,derived)
                VALUES('codex','response',?,'file',?,'main','','',0,?,9,'gpt-5.5','',NULL,?,0,0,0,NULL,0)""", (day, day, day, tokens))
        self.db.commit()
        report = self.ask("ai_query", view="overview", kind="month")
        self.assertEqual(report["deltas"]["tokens"], {"seconds": -350, "percent": -87.5, "open": True})
        self.assertTrue(report["deltas"]["cost"]["open"])
        self.assertTrue(report["agents"][0]["deltas"]["tokens"]["open"] and report["models"][0]["delta_tokens"]["open"])
        track = self.ask("overview_query", kind="month")["tracks"][-1]
        self.assertEqual((track["previous"], track["delta"]["open"], track["basis"]["whole"]), (400, True, True))

    def test_network_data_is_open_and_the_average_session_is_not(self):
        self.db.execute("INSERT INTO network_interfaces VALUES('i','wlan0','wifi',1)")
        self.db.execute("INSERT INTO network_names VALUES('home','Home')")
        for name, day, minutes, received in (("a", "2026-12-14", 60, 100), ("b", "2026-12-19", 60, 700), ("c", self.TODAY, 30, 200)):
            noon = int(dt.datetime.fromisoformat(day + "T12:00:00+00:00").timestamp() * 1000)
            self.db.execute("INSERT INTO network_sessions VALUES(?,?,?,?,?,?,?,1,0)",
                            (name, "i", "home", noon, noon + minutes * 60_000, day, day))
            self.db.execute("INSERT INTO network_session_days VALUES(?,?,?,?,?)", (name, day, minutes * 60_000, received, 0))
            self.db.execute("INSERT INTO network_interface_hours(interface_id,day,hour,rx,tx) VALUES('i',?,12,?,0)", (day, received))
        self.db.commit()
        history = self.ask("network_query", view="history", kind="week")["comparisons"]
        self.assertEqual({key: change.get("open", False) for key, change in history.items()},
                         {"sessions": True, "rx": True, "tx": False, "average_ms": False, "longest_ms": True})
        self.assertEqual(history["average_ms"]["percent"], -50)
        for view, rows in (("interfaces", "interfaces"), ("connections", "networks")):
            self.assertEqual(self.ask("network_query", view=view, kind="week")[rows][0]["delta_rx"], {"seconds": -600, "percent": -75, "open": True})

    def test_devices_mark_totals_but_not_averages(self):
        self.ask("keyboard_begin", session="a" * 32)
        for sequence, date, count in ((1, "2026-12-14", 10), (2, "2026-12-19", 90), (3, self.TODAY, 40)):
            self.ask("keyboard_record", session="a" * 32, sequence=sequence, devices=[{"id": "b" * 64, "name": "Keyboard",
                     "hours": [{"date": date, "hour": 9, "utc_offset": 3600, "counts": {"30": count}}]}])
        self.assertEqual(self.ask("keyboard_query", kind="week")["delta"], {"value": -60, "percent": -60, "open": True})
        from peripheral_reports import comparison
        self.assertEqual(comparison({"clicks": 1, "click_rate": 1}, {"clicks": 2, "click_rate": 2}, True),
                         {"clicks": {"value": -1, "percent": -50, "open": True}, "click_rate": {"value": -1, "percent": -50}})


if __name__ == "__main__":
    unittest.main()
