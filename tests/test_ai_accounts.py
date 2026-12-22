"""AI Activity Phase 4: manual accounts, activity periods, bills, backups v12/v13, restore and deletion.

Why: one active account per agent per day, unknown attribution stays
Unassigned, deleting an account never deletes usage, and AI history survives
backups, older restores and reimports. Depends on the importer fixture in
test_ai_import.py and helper modules; only synthetic homes are read.
"""

import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tests import ai_fixtures as fx
from tests.ai_parity import archive_summary
from tests.test_ai_import import ImportFixture
import ai_import
from ai_accounts import manage
from ai_sources import digest
from ai_reports import accounts, query
from transfer import backup, clear_archive, restore


class AccountFixture(ImportFixture):
    def setUp(self):
        super().setUp()
        ai_import.run(self.db, self.home)

    def act(self, operation, **request):
        return manage(self.db, {"operation": operation, **request})

    def account(self, name="Work", owner="company"):
        result = self.act("ai_account_save", name=name, owner=owner)
        return next(item["id"] for item in result["accounts"] if item["name"] == name)

    def totals(self, **request):
        return query(self.db, {"today": "2026-12-05", "kind": "all", **request})["current"]


class AccountRules(AccountFixture):
    def test_periods_of_one_agent_never_overlap(self):
        work, home = self.account("Work"), self.account("Home", "personal")
        self.act("ai_period_save", account_id=work, provider="codex", start="2026-12-01", end="2026-12-02")
        with self.assertRaisesRegex(ValueError, "already active"):
            self.act("ai_period_save", account_id=home, provider="codex", start="2026-12-02", end=None)
        self.act("ai_period_save", account_id=home, provider="codex", start="2026-12-03", end=None)
        self.act("ai_period_save", account_id=home, provider="claude", start="2026-11-01", end=None)
        with self.assertRaisesRegex(ValueError, "already active"):
            self.act("ai_period_save", account_id=work, provider="codex", start="2027-01-01", end=None)
        with self.assertRaises(ValueError):
            self.act("ai_period_save", account_id=work, provider="codex", start="2026-11-20", end="2026-11-10")
        listing = self.act("ai_accounts")
        self.assertEqual([len(item["periods"]) for item in listing["accounts"]], [2, 1])

    def test_unassigned_ranges_and_attribution(self):
        everything = self.totals()
        self.assertEqual(len(self.act("ai_accounts")["unassigned"]), 2, "one stretch per agent")
        work = self.account()
        self.act("ai_period_save", account_id=work, provider="codex", start="2026-12-02", end="2026-12-02")
        gaps = [(gap["provider"], gap["start"], gap["end"]) for gap in self.act("ai_accounts")["unassigned"]]
        self.assertEqual(sorted(gaps), [("claude", "2026-11-29", "2026-12-02"), ("codex", "2026-12-01", "2026-12-01"),
                                        ("codex", "2026-12-03", "2026-12-04")])
        assigned, rest = self.totals(account=work), self.totals(account="unassigned")
        self.assertEqual(assigned["responses"], 4)
        self.assertEqual(assigned["responses"] + rest["responses"], everything["responses"])

    def test_deleting_an_account_keeps_usage(self):
        before = self.records()
        work = self.account()
        self.act("ai_period_save", account_id=work, provider="codex", start="2026-12-01", end=None)
        self.act("ai_bill_save", account_id=work, plan="Pro", start="2026-12-01", end="2026-12-31",
                 amount_cents=2000, currency="USD", payer="Company")
        with self.assertRaises(ValueError):
            self.act("ai_account_delete", id=work)
        result = self.act("ai_account_delete", id=work, confirm=True)
        self.assertEqual(result["accounts"], [])
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM ai_bills").fetchone()[0], 0)
        self.assertEqual(self.records(), before)

    def test_bills_are_validated_and_never_assign_usage(self):
        work = self.account()
        bill = dict(account_id=work, plan="Plus", start="2026-11-01", end="2026-11-30", amount_cents=2000,
                    currency="EUR", payer="Me")
        self.act("ai_bill_save", **bill)
        with self.assertRaisesRegex(ValueError, "already covers"):
            self.act("ai_bill_save", **dict(bill, start="2026-11-30", end="2026-12-30"))
        for invalid in (dict(currency="eur"), dict(amount_cents=-1), dict(amount_cents=1.5), dict(plan=""),
                        dict(payer="x" * 81), dict(end="2026-10-01")):
            with self.assertRaises(ValueError):
                self.act("ai_bill_save", **{**bill, "start": "2026-12-01", "end": "2026-12-31", **invalid})
        self.act("ai_bill_save", **dict(bill, start="2026-12-01", end="2026-12-31", amount_cents=500, currency="USD"))
        account, = self.act("ai_accounts")["accounts"]
        self.assertEqual(account["spent"], [{"currency": "EUR", "amount_cents": 2000}, {"currency": "USD", "amount_cents": 500}])
        self.assertEqual(self.totals(account=work)["responses"], 0, "bills do not attribute usage")

    def test_listing_reports_usage_per_account_and_bill(self):
        work = self.account()
        self.act("ai_period_save", account_id=work, provider="codex", start="2026-12-02", end="2026-12-02")
        self.act("ai_bill_save", account_id=work, plan="Pro", start="2026-12-01", end="2026-12-31",
                 amount_cents=2000, currency="USD", payer="Me")
        self.act("ai_bill_save", account_id=work, plan="Old", start="2026-11-01", end="2026-11-30",
                 amount_cents=2000, currency="USD", payer="Me")
        account, = accounts(self.db, {"operation": "ai_accounts"})["accounts"]
        expected = self.totals(account=work)
        self.assertEqual(account["usage"]["responses"], expected["responses"])
        self.assertEqual(account["usage"]["tokens"], expected["tokens"]["total"])
        self.assertEqual(account["usage"]["cost"]["low_micros"], expected["cost"]["low_micros"])
        december, november = account["bills"]
        self.assertEqual(december["usage"]["responses"], expected["responses"], "bill covers the attributed day")
        self.assertIsNone(november["usage"], "a bill that ended before the first log paid for use nobody recorded")
        self.assertEqual(account["recorded_since"], "2026-12-01")


class AiBackups(AccountFixture):
    def path(self, name):
        return str(Path(self.folder.name) / name)

    def test_backup_round_trip_keeps_history_after_logs_are_gone(self):
        work = self.account()
        self.act("ai_period_save", account_id=work, provider="claude", start="2026-11-01", end=None)
        self.act("ai_bill_save", account_id=work, plan="Max", start="2026-11-01", end="2026-11-30", amount_cents=10000,
                 currency="USD", payer="Company")
        summary = {provider: archive_summary(self.db, provider) for provider in ("codex", "claude")}
        records = self.records()
        backup(self.db, {"path": self.path("backup.json")})
        text = Path(self.path("backup.json")).read_text()
        self.assertNotIn(fx.CANARY, text)
        self.assertEqual(json.loads(text)["version"], 13)
        clear_archive(self.db, "2026-12-05")
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM ai_records").fetchone()[0], 0)
        for path in (self.home / ".claude").rglob("*.jsonl"):
            path.unlink()
        restore(self.db, {"path": self.path("backup.json"), "confirm": True})
        self.assertEqual(self.records(), records)
        self.assertEqual(len(self.act("ai_accounts")["accounts"][0]["bills"]), 1)
        ai_import.run(self.db, self.home)
        self.assertEqual({provider: archive_summary(self.db, provider) for provider in ("codex", "claude")}, summary,
                         "reimport after restore adds nothing and keeps history whose logs were deleted")

    def test_restored_record_keeps_its_owner_when_only_a_fork_copy_remains(self):
        backup(self.db, {"path": self.path("backup.json")})
        owner = self.db.execute("SELECT session_key FROM ai_records WHERE key=?", (digest("claude", "request", "req_1"),)).fetchone()[0]
        restore(self.db, {"path": self.path("backup.json"), "confirm": True})
        (self.home / ".claude/projects/-home-u-proj" / f"{fx.CLAUDE['S1']}.jsonl").unlink()
        ai_import.run(self.db, self.home)
        self.assertEqual(self.db.execute("SELECT session_key FROM ai_records WHERE key=?", (digest("claude", "request", "req_1"),)).fetchone()[0], owner)

    def test_older_backup_restore_keeps_live_ai_data(self):
        backup(self.db, {"path": self.path("current.json")})
        data = json.loads(Path(self.path("current.json")).read_text())
        data["version"] = 11
        del data["ai"]
        Path(self.path("old.json")).write_text(json.dumps(data))
        work = self.account()
        records = self.records()
        generation = self.db.execute("SELECT value FROM metadata WHERE key='ai_generation'").fetchone()
        restore(self.db, {"path": self.path("old.json"), "confirm": True})
        self.assertEqual(self.records(), records)
        self.assertEqual([item["id"] for item in self.act("ai_accounts")["accounts"]], [work])
        self.assertEqual(ai_import.run(self.db, self.home)["changed_files"], 0, "parse state is kept too")
        after = self.db.execute("SELECT value FROM metadata WHERE key='ai_generation'").fetchone()[0]
        self.assertNotEqual(after, generation[0] if generation else None)

    def test_invalid_ai_section_rejects_the_whole_restore(self):
        backup(self.db, {"path": self.path("current.json")})
        records = self.records()
        data = json.loads(Path(self.path("current.json")).read_text())
        for damage in (lambda ai: ai["records"][0].__setitem__(0, "other"),
                       lambda ai: ai["records"][0].__setitem__(17, -5),
                       lambda ai: ai.__setitem__("periods", [{"id": "0" * 32, "account_id": "1" * 32, "provider": "codex",
                                                              "start": "2026-01-01", "end": None}])):
            broken = json.loads(json.dumps(data))
            damage(broken["ai"])
            Path(self.path("broken.json")).write_text(json.dumps(broken))
            with self.assertRaises(ValueError):
                restore(self.db, {"path": self.path("broken.json"), "confirm": True})
            self.assertEqual(self.records(), records)

    def test_clear_stops_reimport_of_older_history(self):
        clear_archive(self.db, "2026-12-05")
        ai_import.run(self.db, self.home)
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM ai_records").fetchone()[0], 0)
        self.assertTrue(self.db.execute("SELECT COUNT(*) FROM ai_files").fetchone()[0] > 0)


if __name__ == "__main__":
    unittest.main()
