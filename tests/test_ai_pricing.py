"""Estimated API cost: cache math, mixed models, unknown rates, missing versus zero, tiers and filters.

Why: the estimate must price each token bucket once (reasoning is part of
output), never turn an unknown model, unpriced prompt size or unreported bucket
into zero, keep unknown cache-write lifetimes as a range, add exactly before
rounding, and follow the period, agent, model and account filters. Records are
invented and written straight into a temporary archive; no agent log, live
archive or network is used. Depends on helper/ai_pricing.py and ai_reports.py.
"""

from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "helper"))

import ai_pricing
from ai_reports import query
from ai_schema import EVENT_COLUMNS
from store import connect

TODAY = "2026-12-05"
MICROS = 1_000_000
SHORT = 100_000    # tokens per bucket that keep a prompt under every size threshold


def usd(dollars):
    """Dollars to micro-dollars for exact comparisons."""
    return round(dollars * MICROS)


class PricingFixture(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.db = connect(Path(self.folder.name) / "archive.sqlite3")
        self.serial = 0
        self.addCleanup(self.folder.cleanup)
        self.addCleanup(self.db.close)

    def add(self, provider, model, input=0, cache_read=0, cache_write=0, output=0, reasoning=None, derived=0,
            day="2026-12-03", count=1):
        rows = []
        for _ in range(count):
            self.serial += 1
            key = f"{self.serial:032x}"
            record = {"provider": provider, "kind": "response", "key": key, "file_key": "f" * 32, "session_key": "a" * 32,
                      "session_kind": "main", "scope": "", "rank": key, "ts_ms": 0, "day": day, "hour": 12, "model": model,
                      "client": "cli", "effort": None, "input": input, "cache_read": cache_read, "cache_write": cache_write,
                      "output": output, "reasoning": reasoning, "derived": derived}
            rows.append([record[name] for name in EVENT_COLUMNS])
        with self.db:
            self.db.executemany(f"INSERT INTO ai_records({','.join(EVENT_COLUMNS)}) VALUES ({','.join('?' * len(EVENT_COLUMNS))})", rows)

    def cost(self, **request):
        return query(self.db, {"today": TODAY, "hour": 12, "kind": "all", **request})["current"]["cost"]


class CacheMath(PricingFixture):
    def test_claude_buckets_are_priced_once_and_cache_writes_are_a_duration_range(self):
        # Claude Sonnet 4.6: input 3, cache hits 0.30, 5-minute writes 3.75, 1-hour writes 6, output 15 (USD/MTok).
        self.add("claude", "claude-sonnet-4-6", input=MICROS, cache_read=2 * MICROS, cache_write=MICROS,
                 output=MICROS, reasoning=MICROS // 2)
        cost = self.cost()
        self.assertEqual((cost["low_micros"], cost["high_micros"]), (usd(3 + 0.6 + 3.75 + 15), usd(3 + 0.6 + 6 + 15)),
                         "reasoning is inside output and never added again")
        self.assertTrue(cost["complete"])
        self.assertEqual(cost["ranges"], ["claude_cache_write_duration"])
        self.assertEqual((cost["responses"], cost["priced"], cost["tokens"]), (1, 1, 5 * MICROS))

    def test_codex_uncached_input_cache_hits_and_output(self):
        # GPT-5.5 has no separate cache-write price: written tokens stay in uncached input.
        self.add("codex", "gpt-5.5", input=SHORT, cache_read=SHORT, cache_write=None, output=SHORT, reasoning=30_000)
        cost = self.cost()
        self.assertEqual((cost["low_micros"], cost["high_micros"]), (usd(0.5 + 0.05 + 3), usd(0.5 + 0.05 + 3)))
        self.assertTrue(cost["complete"], "an unreported write count does not matter without a write price")

    def test_unreported_codex_cache_writes_make_a_lower_bound_where_writes_cost_more(self):
        self.add("codex", "gpt-5.6-sol", input=SHORT, cache_read=SHORT, cache_write=None, output=SHORT)
        self.add("codex", "gpt-5.6-sol", input=SHORT, cache_write=SHORT)
        cost = self.cost()
        self.assertFalse(cost["complete"])
        self.assertEqual((cost["partial"], cost["priced"]), (1, 1))
        self.assertEqual(cost["partial_reasons"], ["cache_writes_not_reported"])
        self.assertEqual(cost["low_micros"], usd((5 + 0.5 + 30 + 5 + 6.25) / 10))
        self.assertEqual(cost["high_micros"], usd((5 + 0.5 + 30 + 5 + 12.5) / 10), "30-minute to 12-hour write lifetime")
        self.assertEqual(cost["ranges"], ["codex_cache_write_duration"])

    def test_missing_input_bucket_is_partial_not_zero(self):
        self.add("claude", "claude-opus-4-6", input=None, cache_read=0, cache_write=0, output=MICROS)
        cost = self.cost()
        self.assertEqual((cost["partial"], cost["low_micros"]), (1, usd(25)))
        self.assertEqual(cost["partial_reasons"], ["tokens_not_reported"])
        self.assertFalse(cost["complete"])


class Tiers(PricingFixture):
    def test_openai_long_context_applies_above_272k_prompt_tokens(self):
        self.add("codex", "gpt-5.5", input=72_000, cache_read=200_000, output=1000)          # exactly 272K: short
        self.add("codex", "gpt-5.5", input=72_001, cache_read=200_000, output=1000)          # long
        cost = self.cost()
        short = 72_000 * 5 + 200_000 * 0.5 + 1000 * 30
        long = 72_001 * 10 + 200_000 * 1 + 1000 * 45
        self.assertEqual(cost["low_micros"], round(short + long))
        self.assertEqual(cost["ranges"], [])

    def test_calculated_record_over_the_threshold_is_a_tier_range(self):
        self.add("codex", "gpt-5.4", input=300_000, output=1000, derived=1)
        cost = self.cost()
        self.assertEqual((cost["low_micros"], cost["high_micros"]),
                         (round(300_000 * 2.5 + 1000 * 15), round(300_000 * 5 + 1000 * 22.5)))
        self.assertEqual((cost["ranges"], cost["derived"]), (["context_tier"], 1))

    def test_haiku_55_prompt_length_includes_cache_reads_and_writes(self):
        self.add("claude", "claude-haiku-5-5", input=50_000, cache_read=40_000, cache_write=10_000, output=1000)
        self.add("claude", "claude-haiku-5-5", input=50_000, cache_read=40_000, cache_write=10_001, output=1000)
        cost = self.cost()
        short = 50_000 * 0.10 + 40_000 * 0.01 + 10_000 * 0.125 + 1000 * 0.50
        long = 50_000 * 0.50 + 40_000 * 0.05 + 10_001 * 0.625 + 1000 * 2.50
        self.assertEqual(cost["low_micros"], 42_901, f"{short} + {long} rounded half up once")

    def test_prompt_beyond_a_documented_200k_window_is_unpriced(self):
        self.add("claude", "claude-sonnet-4-5-20250929", input=150_000, cache_read=60_000, output=10)
        cost = self.cost()
        self.assertEqual((cost["unpriced"], cost["low_micros"]), (1, None))
        self.assertEqual(cost["unpriced_models"][0]["reason"], "prompt_beyond_published_rates")


class UnknownAndZero(PricingFixture):
    def test_no_responses_is_a_true_zero(self):
        cost = self.cost()
        self.assertEqual((cost["low_micros"], cost["high_micros"], cost["responses"], cost["complete"]), (0, 0, 0, True))

    def test_zero_tokens_on_a_known_model_is_zero_but_unknown_models_are_unavailable(self):
        self.add("claude", "claude-opus-4-8")
        zero = self.cost()
        self.assertEqual((zero["low_micros"], zero["priced"], zero["complete"]), (0, 1, True))
        self.add("codex", "codex-auto-review", input=500, output=10)
        self.add("codex", "unknown", input=10)
        unknown = self.cost(provider="codex")
        self.assertEqual((unknown["low_micros"], unknown["high_micros"]), (None, None), "unknown is not zero")
        self.assertEqual((unknown["unpriced"], unknown["unpriced_tokens"], unknown["unpriced_model_count"]), (2, 520, 2))
        self.assertEqual([item["reason"] for item in unknown["unpriced_models"]], ["no_published_rate"] * 2)
        mixed = self.cost()
        self.assertEqual((mixed["low_micros"], mixed["complete"], mixed["unpriced"]), (0, False, 2))

    def test_only_exact_ids_and_documented_aliases_are_priced(self):
        self.assertIs(ai_pricing.lookup("claude", "claude-sonnet-4-5"), ai_pricing.lookup("claude", "claude-sonnet-4-5-20250929"))
        self.assertIs(ai_pricing.lookup("codex", "gpt-5.6"), ai_pricing.lookup("codex", "gpt-5.6-sol"))
        self.assertEqual(ai_pricing.lookup("codex", "gpt-5-2025-08-07").model, "gpt-5")
        for guess in ("claude-opus-4-1", "claude-sonnet-4-6-20260217", "GPT-5.5", "gpt-5.5-pro", "claude-3-7-sonnet-20250219"):
            self.assertIsNone(ai_pricing.lookup("claude" if guess.startswith("claude") else "codex", guess), guess)
        self.assertIsNone(ai_pricing.lookup("claude", "gpt-5.5"), "IDs never cross agents")


class Aggregation(PricingFixture):
    def test_mixed_models_add_exactly_before_rounding(self):
        # 0.005 USD/MTok per cache-hit token on GPT-5 nano: each response costs 0.005 micro-dollars.
        self.add("codex", "gpt-5-nano", cache_read=1, count=300)
        self.assertEqual(self.cost()["low_micros"], 2, "1.5 micro-dollars rounds once, not 300 times to zero")
        self.add("claude", "claude-opus-4-6", input=1000, output=100)
        self.add("codex", "gpt-5.3-codex", input=1000, cache_read=10_000, output=100)
        total = self.cost()
        parts = [self.cost(provider="claude"), self.cost(provider="codex")]
        self.assertEqual(total["responses"], 302)
        self.assertEqual(total["low_micros"], 12_402, "1.5 + 5,000 + 2,500 + 1,750 + 1,750 + 1,400 micro-dollars")
        self.assertEqual(sum(part["tokens"] for part in parts), total["tokens"])

    def test_lower_estimate_splits_by_bucket_and_agent(self):
        # Sonnet 4.6 at 3 / 0.30 / 3.75 (5-minute writes, the low end) / 15; GPT-5.3-Codex input 1.75.
        self.add("claude", "claude-sonnet-4-6", input=MICROS, cache_read=2 * MICROS, cache_write=MICROS, output=MICROS)
        self.add("codex", "gpt-5.3-codex", input=MICROS)
        self.add("codex", "gpt-unknown", input=MICROS)
        cost = self.cost()
        self.assertEqual(cost["parts_micros"], {"input": usd(3 + 1.75), "cache_read": usd(0.6),
                                                "cache_write": usd(3.75), "output": usd(15)})
        self.assertEqual(cost["agents_micros"], {"claude": usd(3 + 0.6 + 3.75 + 15), "codex": usd(1.75)})
        self.assertEqual(sum(cost["parts_micros"].values()), cost["low_micros"])
        self.assertEqual(sum(cost["agents_micros"].values()), cost["low_micros"])

    def test_nothing_priced_has_no_split(self):
        self.add("codex", "gpt-unknown", input=MICROS)
        self.assertEqual((self.cost()["parts_micros"], self.cost()["agents_micros"]), ({}, {}))

    def test_period_agent_model_and_account_filters(self):
        self.add("claude", "claude-opus-4-6", input=MICROS, day="2026-12-01")
        self.add("claude", "claude-opus-4-6", output=MICROS, day="2026-12-03")
        self.add("codex", "gpt-5.3-codex", input=MICROS, day="2026-12-03")
        self.assertEqual(self.cost(kind="day", anchor="2026-12-03")["low_micros"], usd(25 + 1.75))
        self.assertEqual(self.cost(kind="day", anchor="2026-12-02")["low_micros"], 0)
        self.assertEqual(self.cost(provider="codex")["low_micros"], usd(1.75))
        model = query(self.db, {"today": TODAY, "hour": 12, "kind": "all", "view": "model", "provider": "claude",
                                "model": "claude-opus-4-6"})
        self.assertEqual(model["current"]["cost"]["low_micros"], usd(5 + 25))
        self.assertEqual(model["rates"]["tiers"][0]["rates"]["output"], usd(25))
        with self.db:
            self.db.execute("INSERT INTO ai_accounts VALUES ('a1','Work','company','2026-12-01')")
            self.db.execute("INSERT INTO ai_periods VALUES ('p1','a1','claude','2026-12-02',NULL)")
        work, rest = self.cost(account="a1"), self.cost(account="unassigned")
        self.assertEqual((work["low_micros"], rest["low_micros"]), (usd(25), usd(5 + 1.75)))
        self.assertEqual(work["low_micros"] + rest["low_micros"], self.cost()["low_micros"])

    def test_chart_buckets_and_comparison_use_the_lower_estimate(self):
        self.add("claude", "claude-opus-4-6", input=MICROS, day="2026-12-01")
        self.add("claude", "claude-opus-4-6", output=MICROS, day="2026-12-03")
        self.add("codex", "gpt-unknown", input=MICROS, day="2026-12-04")
        report = query(self.db, {"today": TODAY, "hour": 12, "kind": "week", "anchor": "2026-12-03", "view": "overview"})
        points = {point["date"]: point["cost"] for point in report["chart"]}
        self.assertEqual((points["2026-12-03"], points["2026-12-02"]), (usd(25), 0))
        self.assertIsNone(points["2026-12-04"], "only unpriced responses: a gap, not $0")
        self.assertEqual(sum(value or 0 for value in points.values()), report["current"]["cost"]["low_micros"])
        day = query(self.db, {"today": TODAY, "hour": 12, "kind": "day", "anchor": "2026-12-03", "view": "overview"})
        self.assertEqual(day["deltas"]["cost"]["seconds"], usd(25), "against 2026-12-02, which has history and costs $0")
        self.assertIsNone(query(self.db, {"today": TODAY, "hour": 12, "kind": "day", "anchor": "2026-12-04",
                                          "view": "overview"})["deltas"]["cost"], "nothing priced on 2026-12-04")
        self.assertNotIn("cost", query(self.db, {"today": TODAY, "kind": "all", "view": "agents"})["chart"][0])

    def test_cost_is_only_added_where_it_is_shown(self):
        self.add("claude", "claude-opus-4-6", input=10)
        agents = query(self.db, {"today": TODAY, "kind": "all", "view": "agents"})
        self.assertNotIn("cost", agents["current"])
        self.assertIsNone(query(self.db, {"today": TODAY, "kind": "all", "view": "model", "provider": "codex",
                                          "model": "gpt-test"})["rates"])


class Catalog(unittest.TestCase):
    def test_catalog_is_dated_complete_and_spot_checked_against_the_sources(self):
        self.assertEqual(ai_pricing.SNAPSHOT, "2026-12-22")
        self.assertEqual(ai_pricing.THRESHOLDS, (100_000, 200_000, 272_000))
        for provider, models in ai_pricing.CATALOG.items():
            for name, model in models.items():
                self.assertEqual((model.provider, model.model), (provider, name))
                self.assertIsNone(model.tiers[-1][0], name)
                self.assertTrue(model.source.startswith("https://"), name)
        for provider, aliases in ai_pricing.ALIASES.items():
            for target in aliases.values():
                self.assertIn(target, ai_pricing.CATALOG[provider])
        spot = {("claude", "claude-opus-4-6"): (5, 0.5, 6.25, 10, 25), ("claude", "claude-fable-5-2"): (8, 0.2, 10, 16, 40),
                ("claude", "claude-opus-5-6"): (4, 0.2, 5, 8, 20), ("claude", "claude-sonnet-5-6"): (2, 0.1, 2.5, 4, 10),
                ("codex", "gpt-6.3-astra"): (8, 0.4, 10, 20, 40),
                ("codex", "gpt-5.3-codex"): (1.75, 0.175, 1.75, 1.75, 14), ("codex", "gpt-6.2-sol"): (2, 0.1, 2.5, 5, 10)}
        for (provider, name), expected in spot.items():
            rates = ai_pricing.CATALOG[provider][name].tiers[0][1]
            self.assertEqual(tuple(rates), tuple(usd(value) for value in expected), name)
        long = ai_pricing.CATALOG["codex"]["gpt-6.3-astra"].tiers[1][1]
        self.assertEqual(tuple(long), tuple(usd(value) for value in (16, 0.8, 20, 40, 60)))


if __name__ == "__main__":
    unittest.main()
