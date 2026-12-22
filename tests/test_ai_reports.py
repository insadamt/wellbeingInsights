"""AI Activity Phase 3: period statistics, distinct sessions, filters, comparisons and charts.

Why: reports must count distinct sessions for any period and filter, keep
calculated values separate, keep unreported token categories null and show
missing history as gaps. Depends on the importer fixture in test_ai_import.py
and helper/ai_reports.py; only synthetic homes are read.
"""

from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tests.ai_parity import archive_summary
from tests.test_ai_import import ImportFixture
import ai_import
from ai_reports import ROLLUP, query, roll_up

TODAY = "2026-12-05"


class AiReports(ImportFixture):
    def setUp(self):
        super().setUp()
        ai_import.run(self.db, self.home)

    def report(self, **request):
        return query(self.db, {"today": TODAY, "hour": 12, **request})

    def test_all_time_totals_match_the_imported_records(self):
        result = self.report(kind="all")
        codex, claude = archive_summary(self.db, "codex"), archive_summary(self.db, "claude")
        current = result["current"]
        self.assertEqual(current["sessions"], codex["sessions"] + claude["sessions"])
        self.assertEqual(current["prompts"], codex["prompts"] + codex["prompts_derived"] + claude["prompts"] + claude["prompts_derived"])
        self.assertEqual((current["responses"], current["responses_derived"]), (16, 4), "totals include the calculated part")
        self.assertEqual(current["tokens"]["total"], codex["tokens"]["total"] + claude["tokens"]["total"])
        self.assertEqual(current["tokens_derived"]["total"], codex["tokens_derived"]["total"])
        self.assertEqual(result["period"], {"kind": "all", "start": "2026-11-29", "end": TODAY})

    def test_sessions_are_distinct_for_each_period(self):
        week = self.report(kind="week", anchor="2026-12-04", first_day=1, provider="codex")["current"]["sessions"]
        days = [self.report(kind="day", anchor=day, provider="codex")["current"]["sessions"]
                for day in ("2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04")]
        self.assertEqual(days, [1, 1, 1, 1])
        self.assertEqual(week, 3, "a session active on two days counts once in the week")
        custom = self.report(kind="custom", start="2026-12-03", end="2026-12-04", provider="codex")["current"]
        self.assertEqual(custom["sessions"], 1)

    def test_agent_and_model_filters(self):
        codex = self.report(kind="all", provider="codex")["current"]
        self.assertIsNone(codex["tokens"]["cache_write"], "Codex cache writes are unavailable, not zero")
        self.assertEqual((codex["responses"], codex["responses_derived"]), (11, 4))
        claude = self.report(kind="all", provider="claude")["current"]
        self.assertEqual(claude["tokens"]["cache_write"], 75)
        model = self.report(kind="all", view="model", model="codex-auto-review")["current"]
        self.assertEqual((model["responses"], model["prompts"], model["sessions"]), (1, 0, 0))
        models = {item["model"]: item for item in self.report(kind="all", view="models")["models"]}
        self.assertEqual(models["gpt-other"]["tokens"]["output"], 30)
        with self.assertRaises(ValueError):
            self.report(kind="all", provider="other")

    def test_comparisons_need_earlier_history(self):
        first = self.report(kind="day", anchor="2026-11-29")
        self.assertIsNone(first["deltas"]["responses"], "no history before the first imported day")
        later = self.report(kind="day", anchor="2026-12-02", provider="codex")
        self.assertEqual(later["deltas"]["responses"]["seconds"], 4 - 5)

    def test_chart_shows_gaps_before_history_and_in_the_future(self):
        month = self.report(kind="month", anchor="2026-11-15")["chart"]
        by_date = {point["date"]: point for point in month}
        self.assertIsNone(by_date["2026-11-28"]["responses"])
        self.assertEqual(by_date["2026-11-29"]["responses"], 1)
        week = {point["date"]: point for point in self.report(kind="week", anchor=TODAY, first_day=1)["chart"]}
        self.assertEqual(week["2026-12-03"]["sessions"], 1)
        self.assertIsNone(week["2026-12-06"]["responses"], "future day")
        today = self.report(kind="day", anchor=TODAY)["chart"]
        self.assertEqual((today[12]["responses"], today[13]["responses"]), (0, None))
        derived = {point["date"]: point["responses_derived"] for point in self.report(kind="month", anchor="2026-12-01", provider="codex")["chart"]}
        self.assertEqual(derived["2026-12-02"], 4)

    def test_account_attribution_and_unassigned(self):
        with self.db:
            self.db.execute("INSERT INTO ai_accounts VALUES ('a1','Work','company','2026-12-01')")
            self.db.execute("INSERT INTO ai_periods VALUES ('p1','a1','codex','2026-12-02',NULL)")
        everything = self.report(kind="all")["current"]
        work = self.report(kind="all", account="a1")["current"]
        rest = self.report(kind="all", account="unassigned")["current"]
        self.assertEqual((work["responses"], work["sessions"]), (6, 2))
        for field in ("responses", "prompts", "responses_derived"):
            self.assertEqual(work[field] + rest[field], everything[field])
        self.assertEqual(work["tokens"]["total"] + rest["tokens"]["total"], everything["tokens"]["total"])
        with self.assertRaises(ValueError):
            self.report(kind="all", account="missing")

    def test_status_counts_skipped_and_excluded_input(self):
        status = query(self.db, {"view": "status"})
        codex = next(item for item in status["providers"] if item["id"] == "codex")
        self.assertEqual(codex["files"]["excluded"], 2)
        self.assertEqual(codex["diagnostics"]["malformed_lines"], 1)
        self.assertEqual(codex["diagnostics"]["excluded:remote_host"], 1)
        self.assertEqual(codex["first_day"], "2026-12-01")
        self.assertTrue(status["last_import"])

    def test_working_copy_changes_no_figure(self):
        """The compact copy a report reads must give what the records themselves give, for every group and gap."""
        columns = """SUM(input),SUM(cache_read),SUM(cache_write),SUM(output),SUM(input IS NULL),SUM(cache_write IS NULL),
                     COUNT(DISTINCT CASE WHEN session_kind='main' THEN session_key END)"""
        keys = "day,hour,provider,kind,derived,model"
        roll_up(self.db, "2026-01-01", TODAY)
        records = [tuple(row) for row in self.db.execute(f"SELECT {keys},COUNT(*),{columns} FROM ai_records GROUP BY {keys} ORDER BY {keys}")]
        weighed = columns.replace("SUM(input IS NULL)", "SUM(n*(input IS NULL))").replace("SUM(cache_write IS NULL)", "SUM(n*(cache_write IS NULL))")
        copied = [tuple(row) for row in self.db.execute(f"SELECT {keys},SUM(n),{weighed} FROM {ROLLUP} GROUP BY {keys} ORDER BY {keys}")]
        self.assertEqual(copied, records)
        self.assertGreater(len(records), 10)

    def test_models_carry_their_cost_and_add_up(self):
        report = self.report(kind="all")
        priced = [model["cost"]["low_micros"] for model in report["models"] if model["cost"]["low_micros"] is not None]
        self.assertEqual(sum(priced), report["current"]["cost"]["low_micros"])
        unpriced = next(model for model in report["models"] if model["model"] == "gpt-test")
        self.assertIsNone(unpriced["cost"]["low_micros"], "a model without a published rate has no cost, not $0")

    def test_agents_and_one_model_show_their_last_periods(self):
        for request in ({"view": "agents"}, {"view": "model", "provider": "claude", "model": "claude-sonnet-4-6"}):
            trend = self.report(kind="week", anchor="2026-12-04", first_day=1, **request)["trend"]
            self.assertEqual(len(trend), 7)
            self.assertEqual(trend[-1]["start"], "2026-11-30")
            self.assertFalse(trend[0]["observed"], "weeks before the first record are unknown, not empty")

    def test_empty_archive_reports_no_history(self):
        with self.db:
            self.db.execute("DELETE FROM ai_records")
        result = self.report(kind="week", anchor=TODAY, first_day=1)
        self.assertFalse(result["has_history"])
        self.assertEqual(result["current"]["responses"], 0)
        self.assertTrue(all(point["responses"] is None for point in result["chart"]))


if __name__ == "__main__":
    unittest.main()
