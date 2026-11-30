"""App-query regression tests use temporary archives to verify shares, gaps, and comparison identity."""

import sys
import tempfile
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from analytics import app_query, query
from main import execute
from store import connect, ingest


class AppAnalyticsTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.db = connect(Path(self.folder.name) / "archive.sqlite3")
        ingest(self.db, {"today": "2026-11-15", "days": [
            {"date": "2026-11-03", "active": 200, "apps": {"editor": 200}},
            {"date": "2026-11-10", "active": 1200, "apps": {"editor": 300, "browser": 900}},
            {"date": "2026-11-12", "active": 600, "apps": {"browser": 600}},
        ]})

    def tearDown(self):
        self.db.close()
        self.folder.cleanup()

    def request(self, **changes):
        return {"operation": "app_query", "app_id": "editor", "kind": "week", "first_day": 1,
                "today": "2026-11-15", "request_token": "selection:latest", **changes}

    def test_today_pages_include_every_active_app_and_exclude_yesterday_only(self):
        apps = {f"today-{index}": index + 1 for index in range(65)}
        ingest(self.db, {"today": "2026-11-15", "days": [
            {"date": "2026-11-14", "active": 100, "apps": {"yesterday-only": 100}},
            {"date": "2026-11-15", "active": sum(apps.values()), "apps": apps},
        ]})
        payload = {"operation": "app_list", "kind": "day", "anchor": "2026-11-15",
                   "today": "2026-11-15", "current_only": True, "limit": 50}
        first = execute(self.db, payload)
        second = execute(self.db, {**payload, "offset": 50})
        self.assertEqual(first["total"], 65)
        self.assertEqual(len(first["apps"]), 50)
        self.assertEqual(len(second["apps"]), 15)
        rows = first["apps"] + second["apps"]
        self.assertEqual(len({app["id"] for app in rows}), 65)
        self.assertTrue(all(app["seconds"] > 0 for app in rows))
        self.assertEqual([app["seconds"] for app in rows], list(range(65, 0, -1)))
        self.assertEqual(execute(self.db, {**payload, "search": "yesterday-only"})["total"], 0)
        least = execute(self.db, {**payload, "sort": "least", "limit": 3})
        self.assertEqual([app["seconds"] for app in least["apps"]], [1, 2, 3])
        named = execute(self.db, {**payload, "sort": "name", "limit": 3})
        self.assertEqual([app["name"] for app in named["apps"]], ["today-0", "today-1", "today-10"])
        with self.assertRaises(ValueError):
            execute(self.db, {**payload, "sort": "seconds; DROP TABLE identities"})

    def test_app_totals_share_active_days_and_peak(self):
        result = execute(self.db, self.request())
        self.assertEqual(result["current"]["total"], 300)
        self.assertAlmostEqual(result["current"]["average"], 300 / 7)
        self.assertAlmostEqual(result["current"]["share"], 300 / 1800 * 100)
        self.assertEqual(result["current"]["active_days"], 1)
        self.assertEqual(result["current"]["peak"], {"date": "2026-11-10", "active": 300})
        self.assertEqual(result["total_delta"], {"seconds": 100, "percent": 50.0})

    def test_known_zero_app_day_and_unknown_date_are_distinct(self):
        chart = {day["date"]: day for day in app_query(self.db, self.request())["chart"]}
        self.assertEqual(chart["2026-11-12"]["seconds"], 0)
        self.assertEqual(chart["2026-11-12"]["observed_days"], 1)
        self.assertEqual(chart["2026-11-11"]["observed_days"], 0)

    def test_zero_app_baseline_and_no_baseline(self):
        result = app_query(self.db, self.request(app_id="browser"))
        self.assertEqual(result["total_delta"], {"seconds": 1500, "percent": None})
        self.assertEqual(result["comparison"]["reason"], "zero_baseline")
        result = app_query(self.db, self.request(kind="month"))
        self.assertIsNone(result["total_delta"]["seconds"])
        self.assertEqual(result["comparison"]["reason"], "no_previous_records")

    def test_previous_only_app_has_negative_delta_and_no_peak(self):
        ingest(self.db, {"today": "2026-11-15", "days": [{"date": "2026-11-04", "active": 100, "apps": {"old-app": 100}}]})
        result = app_query(self.db, self.request(app_id="old-app"))
        self.assertEqual(result["current"]["total"], 0)
        self.assertEqual(result["total_delta"], {"seconds": -100, "percent": -100.0})
        self.assertIsNone(result["current"]["peak"])
        self.assertEqual(result["current"]["active_days"], 0)

    def test_identity_is_echoed_without_changing_overview(self):
        before = query(self.db, self.request())
        result = app_query(self.db, self.request())
        self.assertEqual(result["app_id"], "editor")
        self.assertEqual(result["request_token"], "selection:latest")
        self.assertEqual(query(self.db, self.request()), before)
        self.assertEqual(before["current"]["total"], 1800)
        self.assertNotIn("apps", result)

    def test_invalid_app_ids_are_rejected(self):
        for app_id in (None, "", "  ", True, [], "a" * 4097):
            with self.subTest(app_id=app_id), self.assertRaises(ValueError):
                app_query(self.db, self.request(app_id=app_id))

    def test_all_time_and_zero_screen_share(self):
        result = app_query(self.db, self.request(kind="all"))
        self.assertEqual(result["comparison"]["reason"], "all_time")
        ingest(self.db, {"today": "2026-11-15", "days": [{"date": "2026-11-15", "active": 0, "apps": {}}]})
        result = app_query(self.db, self.request(kind="day"))
        self.assertEqual(result["current"]["share"], 0)


if __name__ == "__main__":
    unittest.main()
