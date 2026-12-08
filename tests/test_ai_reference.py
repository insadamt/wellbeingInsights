"""AI Activity Phase 1: the reference counting rules on synthetic Codex and Claude Code homes.

Why: the reference counter validates the future importer against real history,
so its own rules are pinned here with hand-computed expectations. Depends on
tests/ai_fixtures.py and tests/ai_reference; never touches real agent data.
"""

import datetime as dt
import hashlib
import json
from pathlib import Path
import stat
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tests import ai_fixtures as fx
from tests.ai_reference import claude, codex
from tests.ai_reference.common import Tally, period_keys
from tests.ai_reference.report import compare, session_totals

UTC = dt.timezone.utc


def digest_tree(root):
    return {str(path): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(Path(root).rglob("*")) if path.is_file() and not path.name.endswith("-shm")}


def set_read_only(root, read_only):
    """Agent logs are made read-only so any write attempt by the reference fails loudly."""
    for path in sorted(Path(root).rglob("*"), reverse=True):
        if "sqlite" in path.parts:
            continue  # WAL readers need the shared-memory index beside the database.
        if path.is_dir():
            path.chmod(0o555 if read_only else 0o755)
        else:
            path.chmod(stat.S_IRUSR | stat.S_IRGRP if read_only else 0o644)


class ReferenceFixture(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.home = Path(self.folder.name)
        self.codex_home = fx.build_codex(self.home)
        self.writer = fx.build_catalog(self.codex_home)
        self.claude_dir = fx.build_claude(self.home)
        self.addCleanup(self.cleanup)
        self.before = digest_tree(self.home)
        set_read_only(self.home, True)
        self.codex = Tally("codex", zone=UTC)
        self.codex_extra = codex.count(codex.discover_homes(self.home), self.codex)
        self.claude = Tally("claude", zone=UTC)
        self.claude_extra = claude.count([self.claude_dir], self.claude)
        self.codex_summary, self.claude_summary = self.codex.summary(), self.claude.summary()

    def cleanup(self):
        set_read_only(self.home, False)
        self.writer.rollback()
        self.writer.close()
        self.folder.cleanup()

    def copies(self):
        """Session A exists as a plain active file, an archived copy and (with zstd) a compressed copy."""
        return 3 if fx.zstd_available() else 2


class CodexRules(ReferenceFixture):
    def test_counts_direct_and_derived_metrics_separately(self):
        summary = self.codex_summary
        self.assertEqual(summary["sessions"], 3)  # A, B and G; subagent, review and excluded sessions are not sessions
        self.assertEqual((summary["prompts"], summary["prompts_derived"]), (5, 2))
        self.assertEqual((summary["responses"], summary["responses_derived"]), (7, 4))
        self.assertEqual(summary["tokens_direct"], {"input": 920, "cache_read": 1050, "cache_write": None,
                                                    "output": 347, "reasoning": 60, "total": 2317})
        self.assertEqual(summary["tokens_derived"], {"input": 210, "cache_read": 60, "cache_write": None,
                                                     "output": 70, "reasoning": 10, "total": 340})
        self.assertIsNone(summary["tokens"]["cache_write"], "Codex cache writes are not reported, never zero")

    def test_running_totals_skip_repeats_and_restart_after_reset(self):
        diagnostics = self.codex_summary["diagnostics"]
        self.assertEqual(diagnostics["repeated_running_total"], 1)
        self.assertEqual(diagnostics["running_total_reset"], 1)
        self.assertEqual(diagnostics["running_totals_superseded"], self.copies())

    def test_copies_forks_and_unsupported_input(self):
        diagnostics = self.codex_summary["diagnostics"]
        self.assertEqual(diagnostics["duplicate_response_collapsed"], 3 * (self.copies() - 1))
        self.assertEqual(diagnostics["duplicate_prompt_collapsed"], 3 * (self.copies() - 1))
        self.assertEqual((diagnostics["inherited_prompts_skipped"], diagnostics["inherited_responses_skipped"]), (1, 1))
        self.assertEqual(self.codex_extra["inherited_tokens"][fx.SESSION["C"]], 1200)
        self.assertEqual(diagnostics["excluded_session_files:remote_host"], 1)
        self.assertEqual(diagnostics["excluded_session_files:unknown_client"], 1)
        self.assertEqual(diagnostics["malformed_lines"], 1)
        self.assertEqual(diagnostics["incomplete_tail_lines"], 1)
        self.assertEqual(diagnostics["files_without_session_meta"], 1)
        self.assertEqual(diagnostics["unknown_record_type:future_record"], self.copies())

    def test_session_kinds_models_and_metadata(self):
        summary = self.codex_summary
        self.assertEqual(summary["responses_by_session_kind"], {"main": 9, "subagent": 1, "review": 1})
        self.assertEqual(summary["models"]["codex-auto-review"]["responses"], 1)
        self.assertEqual(summary["models"]["gpt-other"]["tokens"]["output"], 30)
        self.assertEqual(summary["responses_by_client"], {"desktop": 5, "vscode": 4, "cli": 2})
        self.assertEqual(summary["responses_by_effort"], {"medium": 9, "high": 1, "low": 1})

    def test_distinct_sessions_per_period(self):
        periods = self.codex_summary["sessions_by_period"]
        self.assertEqual(periods["day"], {"2026-12-01": 1, "2026-12-02": 1, "2026-12-03": 1, "2026-12-04": 1})
        self.assertEqual(periods["week"], {"2026-W49": 3})
        self.assertEqual(periods["month"], {"2026-12": 3})
        self.assertEqual(periods["all"], {"all": 3})
        self.assertEqual(sum(day["sessions"] for day in self.codex_summary["days"].values()), 4,
                         "a session active on two days counts on each day but once per week")

    def test_cross_check_uses_growth_inside_the_file(self):
        ours = session_totals(self.codex)
        result = compare(ours, self.codex_extra["thread_totals"], "growth")
        self.assertEqual(result["larger"], 0, result)
        self.assertEqual(self.codex_extra["thread_totals"][fx.SESSION["D"]], 110, "carried-over review total excluded")


class ClaudeRules(ReferenceFixture):
    def test_prompts_responses_and_tokens(self):
        summary = self.claude_summary
        self.assertEqual(summary["sessions"], 3)
        self.assertEqual((summary["prompts"], summary["prompts_derived"]), (3, 1))
        self.assertEqual((summary["responses"], summary["responses_derived"]), (5, 0))
        self.assertEqual(summary["tokens"], {"input": 17, "cache_read": 310, "cache_write": 75,
                                             "output": 66, "reasoning": 12, "total": 468})

    def test_split_rows_fork_copies_and_exclusions(self):
        diagnostics = self.claude_summary["diagnostics"]
        self.assertEqual(diagnostics["response_block_rows_merged"], 4)
        self.assertEqual(diagnostics["duplicate_response_collapsed"], 1)
        self.assertEqual(diagnostics["duplicate_prompt_collapsed"], 1)
        self.assertEqual(diagnostics["synthetic_error_rows"], 1)
        self.assertEqual(diagnostics["excluded_rows:entrypoint=remote-sandbox"], 2)
        self.assertEqual(diagnostics["malformed_lines"], 1)
        owner = self.claude.responses[("claude", "req_1")]["session"]
        self.assertEqual(owner, ("main", fx.CLAUDE["S1"]), "a fork copy belongs to the original session")

    def test_subagent_usage_counts_but_is_not_a_session(self):
        self.assertEqual(self.claude_summary["responses_by_session_kind"], {"main": 4, "subagent": 1})
        self.assertEqual(self.claude_summary["sessions_by_period"]["week"], {"2026-W48": 1, "2026-W49": 2})
        self.assertEqual(self.claude_summary["sessions_by_period"]["month"], {"2026-11": 1, "2026-12": 2})


class SafetyRules(ReferenceFixture):
    def test_sources_are_unchanged_and_output_is_private(self):
        set_read_only(self.home, False)
        self.assertEqual(digest_tree(self.home), self.before)
        output = json.dumps([self.codex_summary, self.claude_summary])
        self.assertNotIn(fx.CANARY, output)
        self.assertNotIn("/home/u", output)
        for session in [*fx.SESSION.values(), *fx.CLAUDE.values()]:
            self.assertNotIn(session, output)

    def test_week_keys_follow_iso_weeks(self):
        self.assertEqual(period_keys("2026-11-29")["week"], "2026-W48")
        self.assertEqual(period_keys("2026-11-30")["week"], "2026-W49")


if __name__ == "__main__":
    unittest.main()
