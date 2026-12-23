"""What a period is compared with when the one before was recorded only in part, or when a day is still running.

Why: whatever was recorded before is compared, also when it is only a part of the days; only a period without any record
has no comparison. A running day looks low against a whole one. Every case here was found in real use.
Depends on temporary archives only.
"""

import datetime as dt
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from main import execute
from running_total import total_between
from store import connect, ingest

DATE = dt.date.fromisoformat


class Archive(unittest.TestCase):
    TODAY = "2026-12-22"

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.db = connect(Path(self.folder.name) / "archive.sqlite3")

    def tearDown(self):
        self.db.close()
        self.folder.cleanup()

    def request(self, operation, **fields):
        return execute(self.db, {"operation": operation, "today": self.TODAY, "anchor": self.TODAY, "now_hour": 10, **fields})


class PartlyRecorded(Archive):
    """Records that begin in the middle of the period before are compared like any other."""

    def setUp(self):
        super().setUp()
        ingest(self.db, {"today": self.TODAY, "now_minute": 600, "days": [
            {"date": date, "active": active, "apps": {"editor": active}}
            for date, active in (("2026-11-20", 1000), ("2026-11-28", 3000), (self.TODAY, 1500))]})

    def test_the_recorded_days_are_compared(self):
        for compare, mode, before, percent in (("point", "elapsed", 1000, 50), ("whole", "whole", 4000, -62.5)):
            report = self.request("query", kind="month", compare=compare)
            self.assertEqual((report["comparison_basis"]["mode"], report["previous"]["total"], report["total_delta"]["percent"]), (mode, before, percent))
            self.assertEqual(report["apps"][0]["delta"]["percent"], percent)
            track = self.request("overview_query", kind="month", compare=compare)["tracks"][0]
            self.assertEqual((track["basis"]["mode"], track["previous"], track["delta"]["percent"]), (mode, before, percent))

    def test_nothing_recorded_is_nothing_to_compare(self):
        report = self.request("query", kind="month", anchor="2026-11-20")
        self.assertEqual((report["comparison_basis"]["mode"], report["comparison"]["available"]), ("full", False))
        self.assertIsNone(report["total_delta"]["percent"])


class RunningDay(Archive):
    """Yesterday's screen time is noted while it runs, so today can meet the same stretch of it."""

    def save(self, day, minute, active):
        ingest(self.db, {"today": day, "now_minute": minute, "days": [{"date": day, "active": active, "apps": {"editor": active}}]})

    def test_today_meets_yesterday_at_the_same_time(self):
        for minute, active in ((540, 600), (555, 1500), (570, 2400), (900, 9000)):
            self.save("2026-12-21", minute, active)
        self.save(self.TODAY, 562, 1000)
        report = self.request("query", now_minute=555)
        self.assertEqual(report["comparison_basis"]["mode"], "elapsed")
        self.assertEqual(report["previous"]["total"], 1500)
        self.assertEqual(report["total_delta"]["seconds"], 1000 - 1500)
        self.assertIsNone(report["app_usage_delta"]["seconds"], "apps have no running total, so no comparison")

    def test_without_notes_the_whole_day_is_named(self):
        ingest(self.db, {"today": self.TODAY, "now_minute": 600, "days": [
            {"date": "2026-12-21", "active": 9000, "apps": {}}, {"date": self.TODAY, "active": 1000, "apps": {}}]})
        report = self.request("query", now_minute=600)
        self.assertEqual((report["comparison_basis"]["mode"], report["previous"]["total"]), ("full_partial", 9000))

    def test_a_wide_gap_between_notes_gives_no_answer(self):
        points = [[0, 0], [1020, 21600], [1440, 30000]]
        self.assertIsNone(total_between(points, 600), "six hours could lie on either side of ten o'clock")
        self.assertEqual(total_between([[0, 0], [60, 600], [600, 700], [1440, 700]], 300), 650, "an idle gap is known")

    def test_notes_are_kept_for_a_week_and_never_exported(self):
        self.save("2026-12-10", 60, 60)
        self.save(self.TODAY, 60, 60)
        keys = [row[0] for row in self.db.execute("SELECT key FROM metadata WHERE key LIKE 'running:%'")]
        self.assertEqual(keys, ["running:" + self.TODAY])
        path = Path(self.folder.name) / "backup.json"
        self.request("backup", path=str(path))
        self.assertNotIn("running:", path.read_text())


class AgentCoverage(Archive):
    def setUp(self):
        super().setUp()
        for provider, day, tokens in (("codex", "2026-10-20", 7), ("codex", "2026-11-05", 100), ("codex", "2026-12-05", 50), ("claude", "2026-12-08", 900)):
            self.db.execute("""INSERT INTO ai_records(provider,kind,key,file_key,session_key,session_kind,scope,rank,ts_ms,day,hour,
                model,client,effort,input,cache_read,cache_write,output,reasoning,derived)
                VALUES(?,'response',?,?,?,'main','','',0,?,9,'unknown-model','',NULL,?,0,0,0,NULL,0)""",
                            (provider, provider + day, "file", provider + day, day, tokens))
        self.db.commit()

    def test_two_agents_meet_the_one_before(self):
        report = self.request("ai_query", view="agents", kind="month")
        self.assertEqual((report["comparison_basis"]["mode"], report["deltas"]["tokens"]["percent"]), ("elapsed", 850))
        self.assertEqual([agent["id"] for agent in report["agents"]], ["claude", "codex"], "the most used comes first")
        changes = {agent["id"]: agent["deltas"]["tokens"] for agent in report["agents"]}
        self.assertEqual(changes["codex"]["percent"], -50, "an agent recorded in both months keeps its own comparison")
        self.assertIsNone(changes["claude"], "one without earlier logs has none")
        track = self.request("overview_query", kind="month")["tracks"][-1]
        self.assertEqual((track["basis"]["mode"], track["previous"], track["delta"]["percent"]), ("elapsed", 100, 850))

    def test_an_agent_first_used_during_the_period_before_is_compared(self):
        report = self.request("ai_query", view="overview", kind="month", anchor="2026-11-05")
        codex = next(agent for agent in report["agents"] if agent["id"] == "codex")
        self.assertEqual(codex["deltas"]["tokens"]["seconds"], 100 - 7)
        self.assertEqual(report["models"][0]["delta_tokens"]["seconds"], 100 - 7)

    def test_days_before_an_agents_first_log_are_gaps(self):
        chart = self.request("ai_query", view="model", kind="month", provider="claude", model="unknown-model")["chart"]
        self.assertEqual([point["tokens"] for point in chart[:9]], [None] * 7 + [900, 0])

    def test_agents_are_charted_side_by_side(self):
        tracks = self.request("ai_query", view="agents", kind="month")["tracks"]
        self.assertEqual((tracks["codex"]["tokens"]["values"][4], tracks["codex"]["tokens"]["ghost"][4]), (50, 100))
        self.assertIsNone(tracks["claude"]["tokens"]["values"][0])
        self.assertEqual(tracks["claude"]["responses"]["values"][7], 1)


class Duplicates(Archive):
    def test_three_entries_of_one_app_are_one_question(self):
        ingest(self.db, {"today": self.TODAY, "now_minute": 60, "days": [
            {"date": self.TODAY, "active": 900, "apps": {"one": 100, "two": 500, "three": 300}}]})
        self.request("catalog_update", enrich=False, entries=[{"raw_id": raw, "name": "Pinboard"} for raw in ("one", "two", "three")])
        found = self.request("suggestions")
        self.assertEqual(found["total"], 1)
        self.assertEqual([app["seconds"] for app in found["suggestions"][0]["apps"]], [500, 300, 100])
        self.request("dismiss_suggestion", app_ids=[app["canonical_id"] for app in found["suggestions"][0]["apps"]])
        self.assertEqual(self.request("suggestions")["total"], 0)

    def test_an_unnamed_web_app_sorts_by_its_address(self):
        ingest(self.db, {"today": self.TODAY, "now_minute": 60, "days": [
            {"date": self.TODAY, "active": 30, "apps": {"Chess": 10, "Files": 10, "chrome-github.com__login-Default": 10}}]})
        names = [app["name"] for app in self.request("catalog_list")["apps"]]
        self.assertEqual(names, ["Chess", "Files", "chrome-github.com__login-Default"])


if __name__ == "__main__":
    unittest.main()
