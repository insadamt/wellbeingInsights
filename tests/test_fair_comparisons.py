"""When a comparison may carry a percentage: both windows recorded alike, or none is shown.

Why: a month recorded from its 12th day looks like growth against a full one, an agent's days before its first log
look like zero use, and a running day looks low against a whole one. Every case here was found in real use.
Depends on temporary archives only.
"""

import datetime as dt
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from main import execute
from pacing import comparison_basis
from periods import periods
from running_total import total_between
from store import connect, ingest

DATE = dt.date.fromisoformat


class Coverage(unittest.TestCase):
    def basis(self, recorded_from, first_record=None, **selection):
        today = DATE("2026-12-22")
        selection = {"kind": "month", "anchor": "2026-12-22", **selection}
        return comparison_basis(*periods(selection, today, "2000-01-01"), today, 10, True, recorded_from, first_record)

    def test_a_partly_recorded_period_is_uneven(self):
        basis = self.basis("2026-11-12")
        self.assertEqual((basis.mode, str(basis.since)), ("uneven", "2026-11-12"))
        self.assertEqual(str(basis.end), "2026-11-22", "the window stays the same stretch of last month")
        self.assertEqual(basis.payload()["since"], "2026-11-12")

    def test_a_fully_recorded_or_unrecorded_period_is_not(self):
        self.assertEqual(self.basis("2026-11-01").mode, "elapsed")
        self.assertEqual(self.basis("2026-12-03").mode, "elapsed", "nothing recorded is nothing to compare, not half of it")

    def test_one_of_two_sources_missing_makes_it_uneven(self):
        self.assertEqual(self.basis("2026-12-08", first_record="2026-05-20").mode, "uneven")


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

    def test_two_agents_do_not_meet_one(self):
        report = self.request("ai_query", view="agents", kind="month")
        self.assertEqual((report["comparison_basis"]["mode"], report["comparison_basis"]["since"]), ("uneven", "2026-12-08"))
        self.assertEqual([agent["id"] for agent in report["agents"]], ["claude", "codex"], "the most used comes first")
        changes = {agent["id"]: agent["deltas"]["tokens"] for agent in report["agents"]}
        self.assertEqual(changes["codex"]["percent"], -50, "an agent recorded in both months keeps its own comparison")
        self.assertIsNone(changes["claude"], "one without earlier logs has none")
        self.assertEqual(self.request("overview_query", kind="month")["tracks"][-1]["basis"]["mode"], "uneven")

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
