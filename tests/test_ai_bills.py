"""AI bills: plan presets, optional 20% VAT, the schema-13 migration and backup versions 12 and 13.

Why: a preset only fills an editable price, VAT is off unless chosen and is
never applied twice, saved bills keep their exact values (edits are
idempotent and nothing is repriced, renamed or inferred), schema-12 archives
and version-12 backups decode with no tax recorded, and bills never change
usage attribution. Everything runs on disposable archives built from the
synthetic homes in tests/ai_fixtures.py. Depends on helper/ai_plans.py,
ai_accounts.py, ai_backup.py and transfer.py.
"""

from contextlib import closing
import json
from pathlib import Path
import sqlite3
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tests.test_ai_accounts import AccountFixture
from ai_plans import PRESETS, consistent, entered_amount, vat
from store import connect
from transfer import backup, restore

# ai_bills exactly as schema 12 created it (commit 930deb2), for migration tests.
LEGACY_BILLS = """CREATE TABLE ai_bills(
       id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES ai_accounts(id) ON DELETE CASCADE,
       plan TEXT NOT NULL, start TEXT NOT NULL, end TEXT NOT NULL CHECK(end>=start),
       amount_cents INTEGER NOT NULL CHECK(amount_cents>=0), currency TEXT NOT NULL, payer TEXT NOT NULL)"""


class Vat(unittest.TestCase):
    def test_twenty_percent_rounds_half_up_to_cents(self):
        self.assertEqual(vat(2000, "added"), (2000, 400, 2400))
        self.assertEqual(vat(1999, "added"), (1999, 400, 2399))
        self.assertEqual(vat(2, "added"), (2, 0, 2))
        self.assertEqual(vat(3, "added"), (3, 1, 4))
        self.assertEqual(vat(2400, "included"), (2000, 400, 2400), "a receipt total is not taxed again")
        self.assertEqual(vat(9, "included"), (7, 2, 9), "1.5 cents of VAT rounds half up")
        self.assertEqual(vat(2000, None), (2000, None, 2000))
        with self.assertRaises(ValueError):
            vat(2000, "inferred")

    def test_stored_terms_reopen_to_the_same_values(self):
        for entered in (0, 1, 3, 9, 1999, 2000, 12345, 10**10):
            for mode in ("added", "included"):
                base, tax, total = vat(entered, mode)
                self.assertTrue(consistent(total, mode, 2000, tax))
                self.assertEqual(vat(entered_amount(total, mode, tax), mode), (base, tax, total), (entered, mode))
        self.assertFalse(consistent(2400, "added", 2000, 401))
        self.assertFalse(consistent(2400, None, None, 400), "no tax may be recorded without a mode")
        self.assertTrue(consistent(2400, None, None, None))


class BillPresets(AccountFixture):
    def bills(self):
        return self.act("ai_accounts")["accounts"][0]["bills"]

    def save(self, **fields):
        bill = dict(account_id=self.work, plan="Plan", start="2026-11-01", end="2026-11-30", amount_cents=2000,
                    currency="USD", payer="Me") | fields
        self.act("ai_bill_save", **bill)
        return next(item for item in self.bills() if item["start"] == bill["start"])

    def setUp(self):
        super().setUp()
        self.work = self.account()

    def test_presets_are_dated_usd_list_prices_per_agent(self):
        listing = self.act("ai_accounts")
        presets = {item["id"]: item for item in listing["presets"]}
        self.assertEqual(listing["vat_bp"], 2000)
        prices = {key: (item["provider"], item["amount_cents"], item["billing"]) for key, item in presets.items()}
        self.assertEqual(prices, {
            "chatgpt-plus": ("codex", 2000, "month"), "chatgpt-pro-100": ("codex", 10000, "month"),
            "chatgpt-pro-200": ("codex", 20000, "month"), "chatgpt-pro-500": ("codex", 50000, "month"),
            "claude-pro-monthly": ("claude", 2000, "month"), "claude-pro-annual": ("claude", 20000, "year"),
            "claude-max": ("claude", 10000, "month"), "claude-ultra": ("claude", 20000, "month")})
        self.assertEqual(presets["claude-ultra"]["formerly"], "Max 20x")
        self.assertTrue(all(item["currency"] == "USD" and item["verified"] == "2026-12-08" and item["sources"] for item in PRESETS))

    def test_preset_selection_and_overrides_are_stored_as_entered(self):
        bill = self.save(preset="chatgpt-plus", plan="ChatGPT Plus")
        self.assertEqual((bill["preset"], bill["amount_cents"], bill["tax_mode"], bill["tax_cents"]), ("chatgpt-plus", 2000, None, None))
        edited = self.save(id=bill["id"], preset="chatgpt-plus", plan="ChatGPT Plus", amount_cents=1899, currency="EUR")
        self.assertEqual((edited["amount_cents"], edited["currency"]), (1899, "EUR"), "a preset price stays editable")
        kept = self.save(id=bill["id"], preset="claude-ultra", plan="Max 20x", amount_cents=20000)
        self.assertEqual(kept["plan"], "Max 20x", "an existing name is never replaced by the preset name")
        with self.assertRaisesRegex(ValueError, "listed plan"):
            self.save(preset="claude-max-20x", start="2026-12-01", end="2026-12-31")

    def test_vat_on_off_and_idempotent_edits(self):
        added = self.save(preset="claude-pro-monthly", tax_mode="added")
        self.assertEqual((added["amount_cents"], added["tax_cents"], added["tax_rate_bp"], added["tax_mode"]), (2400, 400, 2000, "added"))
        again = self.save(id=added["id"], preset="claude-pro-monthly", tax_mode="added",
                          amount_cents=entered_amount(added["amount_cents"], "added", added["tax_cents"]))
        self.assertEqual(again, added, "saving an unchanged form never taxes twice")
        off = self.save(id=added["id"], amount_cents=2000, tax_mode=None)
        self.assertEqual((off["amount_cents"], off["tax_mode"], off["tax_rate_bp"], off["tax_cents"]), (2000, None, None, None))
        receipt = self.save(start="2026-12-01", end="2026-12-31", amount_cents=2400, tax_mode="included")
        self.assertEqual((receipt["amount_cents"], receipt["tax_cents"]), (2400, 400), "custom receipt keeps its total")
        reopened = self.save(id=receipt["id"], start="2026-12-01", end="2026-12-31", tax_mode="included",
                             amount_cents=entered_amount(receipt["amount_cents"], "included", receipt["tax_cents"]))
        self.assertEqual(reopened, receipt)
        with self.assertRaisesRegex(ValueError, "VAT"):
            self.save(start="2027-01-01", end="2027-01-31", tax_mode="guessed")
        spent = self.act("ai_accounts")["accounts"][0]["spent"]
        self.assertEqual(spent, [{"currency": "USD", "amount_cents": 4400}], "totals are the amounts charged")

    def test_bills_keep_payer_dates_and_never_change_attribution(self):
        self.act("ai_period_save", account_id=self.work, provider="codex", start="2026-12-02", end=None)
        before = (self.totals(account=self.work), self.totals(account="unassigned"))
        bill = self.save(preset="chatgpt-pro-200", amount_cents=20000, tax_mode="added", payer="Company",
                         start="2026-12-02", end="2027-01-01")
        self.assertEqual((bill["payer"], bill["start"], bill["end"], bill["amount_cents"]), ("Company", "2026-12-02", "2027-01-01", 24000))
        self.assertEqual((self.totals(account=self.work), self.totals(account="unassigned")), before)


class BillMigrationAndBackups(AccountFixture):
    def path(self, name):
        return str(Path(self.folder.name) / name)

    def test_schema_12_bills_upgrade_with_no_terms_and_a_recovery_copy(self):
        legacy_path = Path(self.folder.name) / "state" / "legacy.sqlite3"
        legacy = connect(legacy_path)
        legacy.execute("DROP TABLE ai_bills")
        legacy.execute(LEGACY_BILLS)
        legacy.execute("CREATE INDEX ai_bills_account ON ai_bills(account_id,start)")
        legacy.execute("INSERT INTO ai_accounts VALUES (?,'Old','personal','2026-01-01')", ("c" * 32,))
        account = legacy.execute("SELECT id FROM ai_accounts").fetchone()[0]
        legacy.execute("INSERT INTO ai_bills VALUES (?,?,?,?,?,?,?,?)",
                       ("b" * 32, account, "Max 20x", "2026-01-01", "2026-01-31", 18000, "EUR", "Me"))
        legacy.execute("PRAGMA user_version=12")
        legacy.commit()
        legacy.close()
        upgraded = connect(legacy_path)
        try:
            self.assertEqual(upgraded.execute("PRAGMA user_version").fetchone()[0], 14)
            row = dict(upgraded.execute("SELECT * FROM ai_bills").fetchone())
            self.assertEqual(row, {"id": "b" * 32, "account_id": account, "plan": "Max 20x", "start": "2026-01-01",
                                   "end": "2026-01-31", "amount_cents": 18000, "currency": "EUR", "payer": "Me",
                                   "preset": None, "tax_mode": None, "tax_rate_bp": None, "tax_cents": None})
            with self.assertRaises(sqlite3.IntegrityError):
                upgraded.execute("UPDATE ai_bills SET tax_cents=18001")
            recovery, = legacy_path.parent.glob("before-schema-14-*.sqlite3")
            with closing(sqlite3.connect(recovery)) as copy:
                self.assertEqual(copy.execute("PRAGMA user_version").fetchone()[0], 12)
                self.assertEqual(len(copy.execute("SELECT * FROM ai_bills").fetchone()), 8)
        finally:
            upgraded.close()

    def test_version_13_round_trip_and_version_12_bills_decode_without_tax(self):
        work = self.account()
        self.act("ai_bill_save", account_id=work, plan="Claude Pro", start="2026-11-01", end="2026-11-30", amount_cents=2000,
                 currency="USD", payer="Me", preset="claude-pro-monthly", tax_mode="added")
        self.act("ai_bill_save", account_id=work, plan="Receipt", start="2026-12-01", end="2026-12-31", amount_cents=2399,
                 currency="EUR", payer="Me", tax_mode="included")
        bills = self.act("ai_accounts")["accounts"][0]["bills"]
        backup(self.db, {"path": self.path("v13.json")})
        data = json.loads(Path(self.path("v13.json")).read_text())
        self.assertEqual(data["version"], 13)
        restore(self.db, {"path": self.path("v13.json"), "confirm": True})
        self.assertEqual(self.act("ai_accounts")["accounts"][0]["bills"], bills, "terms round-trip exactly")

        legacy = json.loads(json.dumps(data))
        legacy["version"] = 12
        for row in legacy["ai"]["bills"]:
            for key in ("preset", "tax_mode", "tax_rate_bp", "tax_cents"):
                del row[key]
        Path(self.path("v12.json")).write_text(json.dumps(legacy))
        restore(self.db, {"path": self.path("v12.json"), "confirm": True})
        decoded = self.act("ai_accounts")["accounts"][0]["bills"]
        self.assertEqual([(bill["amount_cents"], bill["tax_cents"], bill["tax_mode"], bill["preset"]) for bill in decoded],
                         [(2399, None, None, None), (2400, None, None, None)], "old values exactly, no tax inferred")

    def test_inconsistent_or_mixed_version_bills_reject_the_whole_restore(self):
        work = self.account()
        self.act("ai_bill_save", account_id=work, plan="Plus", start="2026-11-01", end="2026-11-30", amount_cents=2000,
                 currency="USD", payer="Me", preset="chatgpt-plus", tax_mode="added")
        backup(self.db, {"path": self.path("good.json")})
        data = json.loads(Path(self.path("good.json")).read_text())
        damages = (lambda doc: doc["ai"]["bills"][0].__setitem__("tax_cents", 401),
                   lambda doc: doc["ai"]["bills"][0].__setitem__("tax_mode", None),
                   lambda doc: doc["ai"]["bills"][0].__setitem__("preset", "Not A Preset!"),
                   lambda doc: doc.__setitem__("version", 12))
        for damage in damages:
            broken = json.loads(json.dumps(data))
            damage(broken)
            Path(self.path("broken.json")).write_text(json.dumps(broken))
            with self.assertRaises(ValueError):
                restore(self.db, {"path": self.path("broken.json"), "confirm": True})
            self.assertEqual(self.act("ai_accounts")["accounts"][0]["bills"][0]["tax_cents"], 400)


if __name__ == "__main__":
    unittest.main()
