"""Check that in-progress periods compare with the previous period up to the same day and hour, and that reports carry seven-period trends; uses temporary archives only."""

import datetime as dt
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from main import execute
from pacing import Basis, comparison_basis, current_hour, hour_cut, trend_windows
from periods import periods
from store import connect, ingest

DATE = dt.date.fromisoformat


def basis_for(selection, today, now_hour=10, hourly=True):
    today = DATE(today)
    return comparison_basis(*periods(selection, today, "2000-01-01"), today, now_hour, hourly)


class BasisRules(unittest.TestCase):
    def test_today_compares_yesterday_up_to_the_current_hour(self):
        basis = basis_for({"kind": "day", "anchor": "2026-12-09"}, "2026-12-09")
        self.assertEqual(basis, Basis("elapsed", DATE("2026-12-08"), DATE("2026-12-08"), 10, cut=True))
        self.assertEqual(basis.payload(), {"mode": "elapsed", "prior_start": "2026-12-08",
                                           "prior_end": "2026-12-08", "until_hour": 10})
        self.assertEqual(hour_cut(basis), " AND (date<'2026-12-08' OR hour<=10)")

    def test_week_on_its_third_day_keeps_three_prior_days(self):
        selection = {"kind": "week", "anchor": "2026-12-09", "first_day": 1}
        self.assertEqual(basis_for(selection, "2026-12-09"),
                         Basis("elapsed", DATE("2026-11-30"), DATE("2026-12-02"), 10, cut=True))
        daily = basis_for(selection, "2026-12-09", hourly=False)
        self.assertEqual(daily, Basis("elapsed", DATE("2026-11-30"), DATE("2026-12-02"), None, cut=True))
        self.assertEqual(hour_cut(daily), "")

    def test_month_end_clamps_to_the_shorter_previous_month(self):
        self.assertEqual(basis_for({"kind": "month", "anchor": "2026-03-31"}, "2026-03-31"),
                         Basis("elapsed", DATE("2026-02-01"), DATE("2026-02-28"), None, cut=True))
        self.assertEqual(basis_for({"kind": "month", "anchor": "2026-03-28"}, "2026-03-28"),
                         Basis("elapsed", DATE("2026-02-01"), DATE("2026-02-28"), 10, cut=True))

    def test_completed_custom_and_all_time_selections(self):
        self.assertEqual(basis_for({"kind": "week", "anchor": "2026-12-01", "first_day": 1}, "2026-12-09"),
                         Basis("full", DATE("2026-11-23"), DATE("2026-11-29"), None))
        self.assertEqual(basis_for({"kind": "custom", "start": "2026-12-08", "end": "2026-12-09"}, "2026-12-09"),
                         Basis("full", DATE("2026-12-06"), DATE("2026-12-07"), None))
        self.assertEqual(basis_for({"kind": "all"}, "2026-12-09").payload(),
                         {"mode": "none", "prior_start": None, "prior_end": None, "until_hour": None})

    def test_daily_sources_cannot_pace_today(self):
        self.assertEqual(basis_for({"kind": "day"}, "2026-12-09", hourly=False),
                         Basis("full_partial", DATE("2026-12-08"), DATE("2026-12-08"), None))

    def test_current_hour_sources(self):
        self.assertEqual(current_hour({"now_hour": 4}, DATE("2020-01-01")), 4)
        self.assertEqual(current_hour({}, DATE("2020-01-01")), 23)
        with self.assertRaises(ValueError):
            current_hour({"now_hour": 24}, DATE("2020-01-01"))

    def test_trend_windows_are_consecutive_and_oldest_first(self):
        months = trend_windows("month", DATE("2026-02-01"))
        self.assertEqual(months[0], (DATE("2025-08-01"), DATE("2025-08-31")))
        self.assertEqual(months[-1], (DATE("2026-02-01"), DATE("2026-02-28")))
        weeks = trend_windows("week", DATE("2026-12-07"))
        self.assertEqual([len(weeks), weeks[0][0], weeks[-1][1]], [7, DATE("2026-10-26"), DATE("2026-12-13")])
        self.assertEqual(trend_windows("custom", DATE("2026-12-07")), [])


class Archive(unittest.TestCase):
    TODAY = "2026-11-18"

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.db = connect(Path(folder.name) / "archive.sqlite3")
        self.addCleanup(self.db.close)

    def request(self, operation, **fields):
        return execute(self.db, {"operation": operation, "today": self.TODAY, **fields})


class KeyboardPacing(Archive):
    SESSION, FIRST, SECOND = "a" * 32, "b" * 64, "c" * 64

    def keys(self, sequence, date, hour, count, source=None):
        self.request("keyboard_record", session=self.SESSION, sequence=sequence, devices=[
            {"id": source or self.FIRST, "name": "Keyboard",
             "hours": [{"date": date, "hour": hour, "utc_offset": 3600, "counts": {"30": count}}]}])

    def setUp(self):
        super().setUp()
        self.request("keyboard_begin", session=self.SESSION)
        self.keys(1, "2026-11-17", 9, 4)
        self.keys(2, "2026-11-17", 15, 100)
        self.keys(3, self.TODAY, 9, 6)
        self.keys(4, "2026-11-14", 12, 50, self.SECOND)

    def test_today_compares_only_yesterday_up_to_now(self):
        report = self.request("keyboard_query", now_hour=10)
        self.assertEqual(report["previous"]["total"], 4)
        self.assertEqual(report["delta"], {"value": 2, "percent": 50.0})
        self.assertEqual(report["current"]["total"] - report["previous"]["total"], report["delta"]["value"])
        self.assertEqual(report["comparison_basis"], {"mode": "elapsed", "prior_start": "2026-11-17",
                                                      "prior_end": "2026-11-17", "until_hour": 10})
        # A historical `today` without an hour has already ended.
        self.assertEqual(self.request("keyboard_query")["previous"]["total"], 104)
        past = self.request("keyboard_query", anchor="2026-11-17", now_hour=10)
        self.assertEqual(past["comparison_basis"]["mode"], "full")
        self.assertEqual(past["current"]["total"], 104)

    def test_trend_has_seven_days_and_respects_the_device(self):
        trend = self.request("keyboard_query", now_hour=10)["trend"]
        self.assertEqual([entry["start"] for entry in trend],
                         [f"2026-11-{day}" for day in range(12, 19)])
        self.assertEqual([entry["values"]["presses"] for entry in trend], [0, 0, 50, 0, 0, 104, 6])
        self.assertEqual(set(trend[0]["values"]), {"presses", "repeats", "holds"})
        self.assertEqual([entry["observed"] for entry in trend], [False, False] + [True] * 5)
        first = self.request("keyboard_query", device=self.FIRST)["trend"]
        self.assertEqual([entry["values"]["presses"] for entry in first], [0, 0, 0, 0, 0, 104, 6])
        self.assertFalse(first[2]["observed"])
        self.assertEqual(self.request("keyboard_query", kind="custom", start="2026-11-17", end=self.TODAY)["trend"], [])


class WellbeingPacing(Archive):
    def setUp(self):
        super().setUp()
        ingest(self.db, {"today": self.TODAY, "days": [
            {"date": "2026-11-09", "active": 100, "apps": {"editor": 100}},
            {"date": "2026-11-10", "active": 200, "apps": {"editor": 200}},
            {"date": "2026-11-11", "active": 400, "apps": {"browser": 400}},
            {"date": "2026-11-12", "active": 1000, "apps": {"browser": 1000}},
            {"date": "2026-11-16", "active": 300, "apps": {"editor": 300}},
            {"date": "2026-11-17", "active": 50, "apps": {"browser": 50}},
            {"date": self.TODAY, "active": 60, "apps": {"browser": 60}},
        ]})

    def test_today_keeps_the_whole_previous_day(self):
        report = self.request("query", now_hour=10)
        self.assertEqual(report["comparison_basis"]["mode"], "full_partial")
        self.assertEqual(report["total_delta"]["seconds"], 10)
        self.assertEqual(report["previous"]["total"], 50)

    def test_week_in_progress_cuts_whole_days_for_totals_and_apps(self):
        report = self.request("query", kind="week", first_day=1, now_hour=10)
        basis = {"mode": "elapsed", "prior_start": "2026-11-09", "prior_end": "2026-11-11", "until_hour": None}
        self.assertEqual(report["comparison_basis"], basis)
        self.assertEqual(report["previous"]["total"], 700)
        self.assertEqual(report["previous"]["calendar_days"], 3)
        self.assertEqual(report["total_delta"]["seconds"], 410 - 700)
        apps = {app["id"]: app["delta"]["seconds"] for app in report["apps"]}
        self.assertEqual(apps, {"editor": 0, "browser": 110 - 400})
        page = self.request("app_list", kind="week", first_day=1, now_hour=10)
        self.assertEqual(page["comparison_basis"], basis)
        self.assertEqual({app["id"]: app["delta"]["seconds"] for app in page["apps"]}, apps)
        completed = self.request("query", kind="week", first_day=1, anchor="2026-11-12")
        self.assertEqual(completed["comparison_basis"]["mode"], "full")

    def test_week_trend_lists_seven_full_weeks(self):
        trend = self.request("query", kind="week", first_day=1)["trend"]
        self.assertEqual([(entry["start"], entry["end"]) for entry in trend[-2:]],
                         [("2026-11-09", "2026-11-15"), ("2026-11-16", "2026-11-22")])
        self.assertEqual([entry["values"]["total"] for entry in trend], [0] * 5 + [1700, 410])
        self.assertEqual([entry["observed"] for entry in trend], [False] * 5 + [True] * 2)
        self.assertEqual(self.request("query", kind="all").get("trend"), [])


class AiPacing(Archive):
    def add(self, provider, kind, key, day, hour, tokens=0):
        self.db.execute("""INSERT INTO ai_records(provider,kind,key,file_key,session_key,session_kind,scope,rank,
                           ts_ms,day,hour,model,client,effort,input,cache_read,cache_write,output,reasoning,derived)
                           VALUES(?,?,?,?,?,'main','','',0,?,?,'unknown-model','',NULL,?,0,0,0,NULL,0)""",
                        (provider, kind, key, "file-" + provider, f"{provider}-{day}", day, hour,
                         tokens if kind == "response" else None))

    def setUp(self):
        super().setUp()
        for index, (provider, day, hour) in enumerate((("codex", "2026-11-17", 9), ("codex", "2026-11-17", 15),
                                                       ("codex", self.TODAY, 9), ("claude", self.TODAY, 9),
                                                       ("claude", "2026-11-13", 9))):
            self.add(provider, "prompt", f"p{index}", day, hour)
            self.add(provider, "response", f"r{index}", day, hour, 10)
        self.db.commit()

    def test_overview_agents_and_models_use_the_same_paced_window(self):
        report = self.request("ai_query", hour=10)
        self.assertEqual(report["comparison_basis"]["until_hour"], 10)
        self.assertEqual(report["deltas"]["prompts"], {"seconds": 1, "percent": 100.0})
        agents = {agent["id"]: agent["deltas"]["responses"]["seconds"] for agent in report["agents"]}
        self.assertEqual(agents, {"codex": 0, "claude": 1})
        models = {model["provider"]: model["delta_tokens"]["seconds"] for model in report["models"]}
        self.assertEqual(models, {"codex": 0, "claude": 10})
        self.assertEqual(self.request("ai_query", hour=20)["deltas"]["prompts"]["seconds"], 0)

    def test_trend_respects_the_agent_filter(self):
        trend = self.request("ai_query", provider="claude")["trend"]
        self.assertEqual(len(trend), 7)
        self.assertEqual([entry["values"]["prompts"] for entry in trend], [0, 1, 0, 0, 0, 0, 1])
        self.assertEqual(set(trend[-1]["values"]), {"sessions", "prompts", "responses", "tokens", "cost"})
        self.assertEqual(trend[-1]["values"]["tokens"], 10)
        self.assertFalse(trend[0]["observed"])


class NetworkPacing(Archive):
    def setUp(self):
        super().setUp()
        rows = (("2026-11-17", 9, 100), ("2026-11-17", 15, 900), (self.TODAY, 9, 150))
        self.db.executemany("INSERT INTO network_hours VALUES(?,?,?,?,1000,0,0)", ((day, hour, rx, rx) for day, hour, rx in rows))
        self.db.commit()

    def test_overview_paces_hourly_traffic_and_connections_by_day(self):
        report = self.request("network_query", now_hour=10, include_live=False)
        self.assertEqual(report["comparison_basis"]["until_hour"], 10)
        self.assertEqual(report["previous"], {"rx": 100, "tx": 100})
        self.assertEqual(report["delta_rx"], {"seconds": 50, "percent": 50.0})
        self.assertEqual([entry["values"]["rx"] for entry in report["trend"]][-2:], [1000, 150])
        connections = self.request("network_query", view="connections", now_hour=10, include_live=False)
        self.assertEqual(connections["comparison_basis"]["mode"], "full_partial")


if __name__ == "__main__":
    unittest.main()
