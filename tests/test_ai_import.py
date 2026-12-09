"""AI Activity Phase 2: importer parity, idempotency, restart safety, migration and privacy.

Why: the archive must reproduce the Phase 1 reference counter exactly and stay
correct across reimports, crashes, live appends, compression moves and remote
reclassification, without touching agent logs. Depends on tests/ai_fixtures.py,
tests/ai_parity.py and the helper importer; only synthetic homes are read.
"""

from contextlib import closing
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import shutil
import sqlite3
import sys
import tempfile
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "helper"))

from tests import ai_fixtures as fx
from tests.ai_parity import archive_summary, differences, reference_summaries
import ai_import
from store import connect


def digest_tree(root):
    return {str(path): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(Path(root).rglob("*")) if path.is_file() and not path.name.endswith("-shm")}


class ImportFixture(unittest.TestCase):
    def setUp(self):
        self.zone = os.environ.get("TZ")
        os.environ["TZ"] = "UTC"
        time.tzset()
        self.folder = tempfile.TemporaryDirectory()
        root = Path(self.folder.name)
        self.home = root / "home"
        self.codex_home = fx.build_codex(self.home)
        self.writer = fx.build_catalog(self.codex_home)
        fx.build_claude(self.home)
        self.archive = root / "state" / "archive.sqlite3"
        self.db = connect(self.archive)
        self.addCleanup(self.cleanup)

    def cleanup(self):
        self.db.close()
        self.writer.rollback()
        self.writer.close()
        self.folder.cleanup()
        if self.zone is None:
            os.environ.pop("TZ", None)
        else:
            os.environ["TZ"] = self.zone
        time.tzset()

    def records(self):
        return sorted(tuple(row) for row in self.db.execute("SELECT * FROM ai_records"))

    def assert_parity(self):
        reference = reference_summaries(self.home, zone=dt.timezone.utc)
        for provider in ("codex", "claude"):
            self.assertEqual(differences(archive_summary(self.db, provider), reference[provider]), [], provider)

    def session_file(self, name, day="01", stamp="10-00-00"):
        return self.codex_home / f"sessions/2026/12/{day}" / f"rollout-2026-12-{day}T{stamp}-{fx.SESSION[name]}.jsonl"


class ImportParity(ImportFixture):
    def test_matches_reference_for_every_day_and_period(self):
        result = ai_import.run(self.db, self.home)
        self.assertFalse(result["aborted"])
        self.assert_parity()
        summary = archive_summary(self.db, "codex")
        self.assertIsNone(summary["tokens"]["cache_write"], "Codex cache writes stay unavailable")
        self.assertEqual((summary["responses"], summary["responses_derived"]), (7, 4))

    def test_reimport_changes_nothing(self):
        ai_import.run(self.db, self.home)
        before = self.records()
        self.assertEqual(ai_import.run(self.db, self.home)["changed_files"], 0)
        self.assertEqual(self.records(), before)

    def test_fork_copy_belongs_to_the_original_session(self):
        ai_import.run(self.db, self.home)
        owners = {row["session_kind"] for row in self.db.execute(
            "SELECT session_kind FROM ai_records WHERE provider='codex' AND ts_ms < ?",
            (int(dt.datetime(2026, 12, 1, 10, 5, tzinfo=dt.timezone.utc).timestamp() * 1000),))}
        self.assertEqual(owners, {"main"})
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM ai_records WHERE session_kind='subagent' AND provider='codex'").fetchone()[0], 1)


class ImportRobustness(ImportFixture):
    def test_interrupted_import_resumes_without_loss_or_duplicates(self):
        original = ai_import.write_file
        calls = []

        def failing(*args):
            calls.append(1)
            if len(calls) == 4:
                raise KeyboardInterrupt("simulated kill")
            return original(*args)
        with mock.patch.object(ai_import, "BATCH_FILES", 1), mock.patch.object(ai_import, "write_file", failing):
            with self.assertRaises(KeyboardInterrupt):
                ai_import.run(self.db, self.home)
        self.assertGreater(self.db.execute("SELECT COUNT(*) FROM ai_files").fetchone()[0], 0)
        ai_import.run(self.db, self.home)
        self.assert_parity()

    def test_live_append_supersedes_running_totals(self):
        ai_import.run(self.db, self.home)
        path = self.session_file("A")
        with path.open("ab") as stream:
            stream.write(json.dumps(fx.context("2026-12-01T12:00:00Z", "tA4")).encode() + b"\n")
            stream.write(json.dumps(fx.counter("2026-12-01T12:00:04Z", fx.usage(2400, 600, 400, 60), fx.usage(70, 0, 7))).encode() + b"\n")
        os.utime(path, ns=(time.time_ns(), time.time_ns() + 10**9))
        ai_import.run(self.db, self.home)
        derived = self.db.execute("SELECT COUNT(*) FROM ai_records WHERE provider='codex' AND derived=1").fetchone()[0]
        self.assert_parity()
        with path.open("ab") as stream:
            stream.write(json.dumps(fx.record("2026-12-01T12:00:05Z", fx.SESSION["A"], "tA4", "rA9", fx.usage(70, 0, 7), 2207)).encode() + b"\n")
        os.utime(path, ns=(time.time_ns(), time.time_ns() + 2 * 10**9))
        ai_import.run(self.db, self.home)
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM ai_records WHERE provider='codex' AND derived=1").fetchone()[0],
                         derived - 1, "a running total superseded by a per-response record is no longer counted")
        self.assert_parity()

    def test_compression_and_deleted_logs_keep_history(self):
        ai_import.run(self.db, self.home)
        before = self.records()
        path = self.session_file("A")
        path.unlink()
        shutil.rmtree(self.codex_home / "archived_sessions")
        (self.home / ".claude/projects/-home-u-proj" / f"{fx.CLAUDE['S1']}.jsonl").unlink()
        ai_import.run(self.db, self.home)
        self.assertEqual([row[:4] + row[6:] for row in self.records()], [row[:4] + row[6:] for row in before],
                         "copies elsewhere or none at all: every counted record stays")

    def test_catalog_reclassification_removes_remote_sessions(self):
        ai_import.run(self.db, self.home)
        self.writer.commit()
        ai_import.run(self.db, self.home)
        self.assertEqual(archive_summary(self.db, "codex")["sessions"], 2)
        self.assert_parity()

    def test_generation_change_stops_the_run(self):
        original = ai_import.Run.flush

        def bump_then_flush(job, extra=None):
            with job.db:
                job.db.execute("INSERT OR REPLACE INTO metadata VALUES ('ai_generation','9')")
            return original(job, extra)
        with mock.patch.object(ai_import.Run, "flush", bump_then_flush):
            self.assertTrue(ai_import.run(self.db, self.home)["aborted"])
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM ai_records").fetchone()[0], 0)


class ImportSafety(ImportFixture):
    def test_sources_unchanged_and_archive_private(self):
        before = digest_tree(self.home)
        ai_import.run(self.db, self.home)
        self.assertEqual(digest_tree(self.home), before)
        self.db.commit()
        dump = "\n".join(self.db.iterdump())
        for secret in [fx.CANARY, "/home/u", "req_1", "msg_", "rA1", "uA1", *fx.SESSION.values(), *fx.CLAUDE.values()]:
            self.assertNotIn(secret, dump)

    def test_schema_11_archive_upgrades_and_keeps_history(self):
        self.db.close()
        legacy_path = self.archive.with_name("legacy.sqlite3")
        legacy = connect(legacy_path)
        legacy.execute("INSERT INTO days VALUES ('2026-11-01',60,'{}',60,'{}',0,'{}',1)")
        for table in ("ai_bills", "ai_periods", "ai_accounts", "ai_lineage", "ai_records", "ai_turns", "ai_events", "ai_files"):
            legacy.execute(f"DROP TABLE {table}")
        legacy.execute("PRAGMA user_version=11")
        legacy.commit()
        legacy.close()
        upgraded = connect(legacy_path)
        try:
            self.assertEqual(upgraded.execute("PRAGMA user_version").fetchone()[0], 14)
            self.assertEqual(upgraded.execute("SELECT active FROM days").fetchone()[0], 60)
            self.assertEqual(upgraded.execute("SELECT COUNT(*) FROM ai_records").fetchone()[0], 0)
            recovery, = self.archive.parent.glob("before-schema-14-*.sqlite3")
            with closing(sqlite3.connect(recovery)) as copy:
                self.assertEqual(copy.execute("PRAGMA user_version").fetchone()[0], 11)
        finally:
            upgraded.close()
        self.db = connect(self.archive)

    def test_schema_13_archive_gets_the_covering_report_index(self):
        self.db.close()
        legacy_path = self.archive.with_name("legacy13.sqlite3")
        legacy = connect(legacy_path)
        legacy.execute("DROP INDEX ai_records_report")
        legacy.execute("CREATE INDEX ai_records_day ON ai_records(day,provider)")
        legacy.execute("PRAGMA user_version=13")
        legacy.commit()
        legacy.close()
        upgraded = connect(legacy_path)
        try:
            indexes = {row[0] for row in upgraded.execute("SELECT name FROM sqlite_master WHERE type='index' AND tbl_name='ai_records'")}
            self.assertIn("ai_records_report", indexes)
            self.assertNotIn("ai_records_day", indexes)
            plan = " ".join(row[-1] for row in upgraded.execute(
                "EXPLAIN QUERY PLAN SELECT SUM(input),COUNT(DISTINCT session_key) FROM ai_records WHERE day BETWEEN '2026-01-01' AND '2026-12-31'"))
            self.assertIn("COVERING INDEX ai_records_report", plan)
        finally:
            upgraded.close()
        self.db = connect(self.archive)


if __name__ == "__main__":
    unittest.main()
