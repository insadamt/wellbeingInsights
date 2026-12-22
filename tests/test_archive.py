"""Regression tests for archival, periods, and data transfer; uses isolated temporary databases."""

import datetime as dt
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from analytics import periods, query
from main import execute
from store import connect, ingest, metadata, read_days
from transfer import backup, export_csv, restore


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.path = Path(self.folder.name) / "archive.sqlite3"
        self.db = connect(self.path)

    def tearDown(self):
        self.db.close()
        self.folder.cleanup()

    def import_day(self, date="2026-11-15", active=600, apps=None, today=None):
        return ingest(self.db, {"today": today or date, "days": [
            {"date": date, "active": active, "apps": apps if apps is not None else {"editor": active}}
        ]})

    def report(self, **selection):
        return query(self.db, {"today": "2026-11-15", **selection})

    def test_screen_time_and_app_usage_are_separate(self):
        self.import_day(date="2026-11-14", active=500, apps={"editor": 300})
        self.import_day(active=700, apps={"editor": 200, "browser": 100})
        result = self.report()
        self.assertEqual(result["current"]["total"], 700)
        self.assertEqual(result["current"]["app_usage"], 300)
        self.assertEqual(result["app_usage_delta"]["seconds"], 0)
        self.assertAlmostEqual(result["apps"][0]["share"], 200 / 700 * 100)
        self.assertEqual(self.report(kind="all")["current"]["app_usage"], 600)

    def test_import_updates_without_double_counting(self):
        self.import_day()
        self.import_day()
        self.import_day(active=900)
        report = self.report()
        self.assertEqual(report["current"]["total"], 900)
        self.assertEqual(report["apps"][0]["seconds"], 900)

    def test_same_day_reset_retains_prior_segment_and_is_idempotent(self):
        self.import_day(active=600)
        self.import_day(active=0, apps={})
        self.import_day(active=120, apps={"browser": 120})
        self.import_day(active=120, apps={"browser": 120})
        report = self.report()
        self.assertEqual(report["current"]["total"], 720)
        self.assertEqual({app["id"]: app["seconds"] for app in report["apps"]}, {"editor": 600, "browser": 120})

    def test_a_counter_that_comes_back_a_little_short_is_not_a_new_one(self):
        """DMS reports the running minute before it saves it, so a crash or a suspend can take up to two minutes back."""
        self.import_day(active=5037, apps={"editor": 4037, "browser": 1000})
        for active, apps, total in ((5000, {"editor": 4000, "browser": 1000}, 5037), (4917, {"editor": 3917, "browser": 1000}, 5037),
                                    (5020, {"editor": 4000, "browser": 1020}, 5037), (5100, {"editor": 4000, "browser": 1100}, 5100)):
            with self.subTest(active=active):
                self.import_day(active=active, apps=apps)
                report = self.report()
                self.assertEqual(report["current"]["total"], total)
                self.assertEqual(sum(app["seconds"] for app in report["apps"]), total)
        # Two minutes and a second are more than DMS can lose.
        self.import_day(active=4979, apps={"editor": 3879, "browser": 1100})
        self.assertEqual(self.report()["current"]["total"], 5100 + 4979)

    def test_a_finished_day_that_ended_short_stays_as_it_was(self):
        self.import_day(date="2026-11-14", active=5037, apps={"editor": 5037})
        self.import_day(date="2026-11-14", active=5000, apps={"editor": 5000}, today="2026-11-15")
        self.assertEqual(self.report(anchor="2026-11-14")["current"]["total"], 5037)

    def older_version_counted_twice(self, date, active, apps, again):
        """How versions before this one saved a day whose counter came back short: everything before it on top."""
        self.import_day(date=date, active=sum(again.values()), apps=again, today="2026-11-15")
        with self.db:
            total = dict(again)
            for app, value in apps.items():
                total[app] = total.get(app, 0) + value
            self.db.execute("UPDATE days SET active=?,apps=?,offset_active=?,offset_apps=? WHERE date=?",
                            (active + sum(again.values()), json.dumps(total), active, json.dumps(apps), date))
            self.db.executemany("UPDATE daily_apps SET seconds=? WHERE date=? AND raw_id=?", ((value, date, app) for app, value in total.items()))

    def history(self, days):
        return ingest(self.db, {"today": "2026-11-15", "days": [{"date": date, "active": sum(apps.values()), "apps": apps} for date, apps in days.items()]})

    def test_a_day_an_older_version_counted_twice_is_put_right(self):
        before, twice = {"editor": 700, "browser": 50}, {"editor": 3000, "browser": 95, "notes": 1253}
        self.import_day(date="2026-11-11", active=750, apps=before)
        self.older_version_counted_twice("2026-11-12", 2348, {"editor": 1000, "browser": 95, "notes": 1253}, twice)
        self.assertEqual(self.report(kind="month", anchor="2026-11-12")["current"]["total"], 750 + 4348 + 2348)
        result = self.history({"2026-11-11": before, "2026-11-12": twice, "2026-11-15": {"editor": 60}})
        self.assertIn("2026-11-12", result["changed_dates"])
        report = self.report(kind="day", anchor="2026-11-12")
        self.assertEqual(report["current"]["total"], 4348)
        self.assertEqual({app["id"]: app["seconds"] for app in report["apps"]}, twice)
        self.assertEqual(self.report(kind="month", anchor="2026-11-12")["current"]["total"], 750 + 4348 + 60)

    def test_time_that_was_really_counted_before_a_reset_stays(self):
        before, again = {"editor": 700}, {"editor": 3000, "browser": 95}
        for reason, first, earlier, held in (("DMS forgot the days before, so it was reset", "2026-11-11", {}, {"editor": 1000}),
                                             ("the day has more of an app than the counter", "2026-11-11", before, {"editor": 1000, "browser": 300}),
                                             ("there is no earlier day to prove it", "2026-11-13", {}, {"editor": 1000})):
            with self.subTest(reason):
                self.tearDown()
                self.setUp()
                self.import_day(date=first, active=700, apps=before, today="2026-11-15")
                self.older_version_counted_twice("2026-11-12", sum(held.values()), held, again)
                self.history({first: earlier, "2026-11-12": again, "2026-11-15": {"editor": 60}})
                self.assertEqual(self.report(anchor="2026-11-12")["current"]["total"], sum(held.values()) + sum(again.values()))

    def test_batched_reset_retains_peak_when_new_counters_surpass_it(self):
        self.import_day(active=600)
        local = "2026-11-15"
        batch = {
            "today": local, "live_counters": True, "checkpoint_batch": "single-operation",
            "days": [{"date": local, "active": 950, "apps": {"browser": 950}}],
            "checkpoints": [{"date": local, "active": 750, "apps": {"editor": 750}},
                                  {"date": local, "active": 5, "apps": {"browser": 5}}],
        }
        result = ingest(self.db, batch)
        self.assertEqual(result["changed_dates"], [local])
        self.assertEqual(result["counters"]["offset"], 750)
        retry = ingest(self.db, batch)
        self.assertEqual(retry["counters"]["offset"], 750)
        self.assertEqual(self.report()["current"]["total"], 1700)
        self.assertEqual({app["id"]: app["seconds"] for app in self.report()["apps"]},
                         {"editor": 750, "browser": 950})

    def test_today_basis_includes_previous_and_source_identity(self):
        self.import_day(date="2026-11-14", active=250, today="2026-11-15")
        self.import_day(active=400)
        report = self.report(live_basis=True)
        basis = report["live_basis"]
        identity = basis["aliases"]["editor"]
        self.assertEqual(basis["counters"]["active"], 400)
        self.assertEqual(basis["previous_apps"][identity], 250)
        self.assertEqual(basis["identities"][identity]["source_ids"], ["editor"])
        self.assertNotIn("live_basis", self.report(kind="day", anchor="2026-11-14", live_basis=True))

    def test_historical_clear_preserves_archive(self):
        self.import_day(date="2026-11-14", today="2026-11-15")
        self.import_day(date="2026-11-14", active=0, apps={}, today="2026-11-15")
        self.import_day(date="2026-11-14", active=0, apps={}, today="2026-11-15")
        self.assertEqual(self.report(anchor="2026-11-14")["current"]["total"], 600)

    def test_old_records_survive_new_import_and_reopen(self):
        self.import_day(date="2025-01-01")
        self.import_day()
        self.db.close()
        self.db = connect(self.path)
        self.assertEqual(self.report(kind="all")["current"]["total"], 1200)

    def test_catchup_imports_missed_days(self):
        for date in ("2026-11-12", "2026-11-13", "2026-11-14", "2026-11-15"):
            self.import_day(date=date, today="2026-11-15")
        self.assertEqual(self.report(kind="custom", start="2026-11-12", end="2026-11-15")["current"]["total"], 2400)

    def test_historical_synthetic_zero_is_unknown_but_observed_today_zero_is_known(self):
        self.import_day(date="2026-11-14", active=0, today="2026-11-15")
        self.import_day(active=100)
        self.assertIsNone(self.report()["total_delta"]["seconds"])
        self.import_day(date="2026-11-14", active=0)
        result = self.report()
        self.assertEqual(result["total_delta"], {"seconds": 100, "percent": None})

    def test_day_compares_against_whole_yesterday(self):
        self.import_day(date="2026-11-14", active=3600)
        self.import_day(active=900)
        result = self.report()
        self.assertEqual(result["total_delta"], {"seconds": -2700, "percent": -75.0})
        self.assertEqual(result["apps"][0]["delta"], result["total_delta"])

    def test_month_in_progress_uses_same_elapsed_days_and_elapsed_average(self):
        for day in range(1, 31):
            self.import_day(date=f"2026-10-{day:02d}", active=0)
        for day in range(1, 15):
            self.import_day(date=f"2026-11-{day:02d}", active=0)
        self.import_day(date="2026-10-15", active=1200)
        self.import_day(date="2026-10-31", active=3100)
        self.import_day(active=1500)
        result = self.report(kind="month")
        self.assertEqual(result["previous"]["end"], "2026-10-15")
        self.assertEqual(result["current"]["calendar_days"], 15)
        self.assertEqual(result["current"]["average"], 100)
        self.assertEqual(result["previous"]["average"], 80)
        self.assertEqual(result["total_delta"]["seconds"], 300)
        completed = self.report(kind="month", anchor="2026-11-01", today="2026-12-02")
        self.assertEqual(completed["previous"]["end"], "2026-10-31")
        self.assertEqual(completed["total_delta"]["seconds"], 1500 - 4300)
        self.assertEqual(completed["comparison_basis"]["mode"], "full")

    def test_gaps_compare_recorded_totals(self):
        self.import_day(date="2026-10-10", active=3100)
        self.import_day(active=1500)
        result = self.report(kind="month")
        self.assertEqual(result["current"]["total"], 1500)
        self.assertEqual(result["total_delta"]["seconds"], -1600)
        self.assertEqual(result["comparison"]["reason"], "recorded_totals")
        self.assertEqual(result["comparison"]["previous_observed_days"], 1)

    def test_missing_baseline_has_explicit_reason(self):
        self.import_day(active=1500)
        result = self.report(kind="month")
        self.assertIsNone(result["total_delta"]["percent"])
        self.assertEqual(result["comparison"]["reason"], "no_previous_records")
        self.assertFalse(result["comparison"]["available"])

    def test_known_zero_baseline_is_not_missing(self):
        self.import_day(date="2026-11-14", active=0)
        self.import_day(active=300)
        result = self.report()
        self.assertEqual(result["total_delta"], {"seconds": 300, "percent": None})
        self.assertEqual(result["comparison"]["reason"], "zero_baseline")
        self.assertTrue(result["comparison"]["available"])

    def test_all_time_comparison_is_explicitly_disabled(self):
        self.import_day()
        self.assertEqual(self.report(kind="all")["comparison"]["reason"], "all_time")

    def test_no_current_records_does_not_claim_negative_usage(self):
        self.import_day(date="2026-11-14")
        result = self.report()
        self.assertEqual(result["comparison"]["reason"], "no_current_records")
        self.assertIsNone(result["total_delta"]["seconds"])

    def test_previous_only_app_gets_negative_delta(self):
        self.import_day(date="2026-11-14", apps={"browser": 600})
        self.import_day(active=300)
        apps = {app["id"]: app for app in self.report()["apps"]}
        self.assertEqual(apps["browser"]["delta"], {"seconds": -600, "percent": -100.0})
        self.assertEqual(apps["editor"]["delta"], {"seconds": 300, "percent": None})

    def test_all_time_has_no_comparison_and_monthly_buckets(self):
        self.import_day(date="2025-12-31")
        self.import_day()
        result = self.report(kind="all")
        self.assertIsNone(result["previous"])
        self.assertTrue(result["monthly"])
        self.assertEqual(sum(bucket["seconds"] for bucket in result["chart"]), 1200)

    def test_batch_validation_prevents_partial_write(self):
        with self.assertRaises(ValueError):
            ingest(self.db, {"today": "2026-11-15", "days": [
                {"date": "2026-11-14", "active": 600, "apps": {}},
                {"date": "2026-11-15", "active": -1, "apps": {}}
            ]})
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM days").fetchone()[0], 0)

    def test_sql_failure_rolls_back_batch(self):
        self.db.execute("CREATE TRIGGER reject_day BEFORE INSERT ON days WHEN NEW.date = '2026-11-15' BEGIN SELECT RAISE(ABORT, 'injected'); END")
        with self.assertRaises(sqlite3.IntegrityError):
            ingest(self.db, {"today": "2026-11-15", "days": [
                {"date": "2026-11-14", "active": 600, "apps": {}},
                {"date": "2026-11-15", "active": 300, "apps": {}}
            ]})
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM days").fetchone()[0], 0)

    def test_invalid_or_duplicate_source_dates_rejected(self):
        for days in ([{"date": "2026-11-16", "active": 0, "apps": {}}],
                     [{"date": "2026-11-15", "active": 0, "apps": {}}] * 2,
                     [{"date": "2026-11-15", "active": True, "apps": {}}],
                     [{"date": "2026-11-15", "active": 5, "apps": {"browser": 6}}]):
            with self.subTest(days=days), self.assertRaises(ValueError):
                ingest(self.db, {"today": "2026-11-15", "days": days})

    def test_backup_restore_preserves_reset_state_and_recovery_copy(self):
        self.import_day()
        self.import_day(active=100)
        backup_path = Path(self.folder.name) / "backup.json"
        backup(self.db, {"path": str(backup_path)})
        self.import_day(active=200)
        result = restore(self.db, {"path": str(backup_path)})
        self.assertTrue(Path(result["recovery_backup"]).exists())
        self.assertEqual(self.report()["current"]["total"], 700)
        self.import_day(active=150)
        self.assertEqual(self.report()["current"]["total"], 750)

    def test_malformed_backup_does_not_replace_archive(self):
        self.import_day()
        backup_path = Path(self.folder.name) / "bad.json"
        backup(self.db, {"path": str(backup_path)})
        data = json.loads(backup_path.read_text())
        data["days"][0]["active"] = 5
        backup_path.write_text(json.dumps(data))
        with self.assertRaises(ValueError):
            restore(self.db, {"path": str(backup_path)})
        self.assertEqual(self.report()["current"]["total"], 600)
        self.assertEqual(list(Path(self.folder.name).glob("before-restore-*")), [])

    def test_status_names_the_archive_its_size_and_its_first_day(self):
        previous = os.environ.get("XDG_STATE_HOME")
        os.environ["XDG_STATE_HOME"] = self.folder.name
        try:
            empty = execute(self.db, {"operation": "status", "request_token": "one"})
            self.assertEqual((empty["request_token"], empty["since"]), ("one", None))
            self.import_day(date="2026-11-14")
            self.import_day()
            status = execute(self.db, {"operation": "status"})
            self.assertEqual(status["since"], "2026-11-14")
            self.assertTrue(status["path"].startswith(self.folder.name))
        finally:
            if previous is None:
                del os.environ["XDG_STATE_HOME"]
            else:
                os.environ["XDG_STATE_HOME"] = previous

    def test_export_range_and_formula_escaping(self):
        self.import_day(date="2026-11-14")
        self.import_day(apps={"=formula": 600})
        path = Path(self.folder.name) / "usage.csv"
        export_csv(self.db, {"path": str(path), "start": "2026-11-15", "end": "2026-11-15"})
        text = path.read_text()
        self.assertNotIn("2026-11-14", text)
        self.assertIn("'=formula", text)
        self.assertIn("total,,600", text)

    def test_export_cannot_overwrite_database(self):
        self.import_day()
        with self.assertRaises(ValueError):
            backup(self.db, {"path": str(self.path)})
        self.assertEqual(self.report()["current"]["total"], 600)

    def test_destructive_operations_require_confirmation(self):
        self.import_day()
        for operation in ("clear", "restore"):
            with self.subTest(operation=operation), self.assertRaises(ValueError):
                execute(self.db, {"operation": operation})
        execute(self.db, {"operation": "clear", "confirm": True, "today": "2026-11-15"})
        self.import_day(date="2026-11-14", today="2026-11-15")
        self.assertEqual(self.report(kind="all")["current"]["total"], 0)
        self.assertEqual(metadata(self.db)["ingest_floor"], "2026-11-15")

    def test_initial_schema_and_future_version_guard(self):
        self.assertEqual(self.db.execute("PRAGMA user_version").fetchone()[0], 14)
        self.db.execute("PRAGMA user_version = 999")
        self.db.close()
        with self.assertRaises(ValueError):
            connect(self.path)
        self.db = sqlite3.connect(self.path)

    def test_cli_json_and_failed_input_are_isolated(self):
        main = Path(__file__).resolve().parents[1] / "helper/main.py"
        env = {**os.environ, "XDG_STATE_HOME": self.folder.name, "PYTHONDONTWRITEBYTECODE": "1"}
        success = subprocess.run([sys.executable, str(main)], input='{"operation":"status"}', text=True, capture_output=True, env=env)
        self.assertEqual(success.returncode, 0)
        self.assertTrue(json.loads(success.stdout)["ok"])
        failed = subprocess.run([sys.executable, str(main)], input='{"operation":"unknown"}', text=True, capture_output=True, env=env)
        self.assertEqual(failed.returncode, 1)
        self.assertFalse(json.loads(failed.stdout)["ok"])
        self.assertIn("Unknown operation", failed.stderr)


class CalendarTests(unittest.TestCase):
    def ranges(self, **selection):
        return periods(selection, dt.date(2026, 11, 15), None)

    def test_leap_month_and_unequal_months(self):
        result = self.ranges(kind="month", anchor="2024-03-15")
        self.assertEqual(result[3:], (dt.date(2024, 2, 1), dt.date(2024, 2, 29)))

    def test_week_starts_sunday_and_monday(self):
        self.assertEqual(self.ranges(kind="week", first_day=0)[1].isoformat(), "2026-11-15")
        self.assertEqual(self.ranges(kind="week", first_day=1)[1].isoformat(), "2026-11-09")

    def test_year_baseline_and_custom_length(self):
        self.assertEqual(self.ranges(kind="year")[3:], (dt.date(2025, 1, 1), dt.date(2025, 12, 31)))
        self.assertEqual(self.ranges(kind="custom", start="2026-11-01", end="2026-11-10")[3:], (dt.date(2026, 10, 22), dt.date(2026, 10, 31)))

    def test_reversed_future_and_unknown_ranges(self):
        for selection in ({"kind": "custom", "start": "2026-11-10", "end": "2026-11-01"},
                          {"anchor": "2026-11-16"}, {"kind": "nonsense"},
                          {"kind": "week", "first_day": 7}):
            with self.subTest(selection=selection), self.assertRaises(ValueError):
                self.ranges(**selection)


if __name__ == "__main__":
    unittest.main()
