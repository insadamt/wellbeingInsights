"""Estimated API cost: a dated catalog of published API token rates and exact cost arithmetic.

Why: AI Activity can show what the counted tokens would cost at standard,
publicly listed, first-party pay-as-you-go API rates. It is a hypothetical
equivalent, never an invoice, subscription spend, quota or saving. All history
is repriced at the rates read on SNAPSHOT from the official pricing and model
pages; Batch, Flex, Fast/priority, background, regional, data-residency and
cloud-partner variants are never applied. Only exact model IDs and aliases the
documentation names are matched. Unknown models, prompt sizes the documentation
does not price and token buckets an agent did not report are never priced as
zero: they are counted as unpriced or partial, so the result is a lower bound.
Cache-write lifetimes are not logged, so their cost is a sourced low–high
range. Sums are exact integers (1e-12 USD) rounded once to micro-dollars.
Reasoning tokens are already part of output and are never added again.
The lower estimate is also split by token bucket and by agent, so the page can
show where the cost comes from; each split adds up to it before rounding.
Depends only on the standard library.
"""

from decimal import Decimal
from typing import NamedTuple

SNAPSHOT = "2026-12-22"
CATALOG_VERSION = 2
SOURCES = {
    "codex": "https://developers.openai.com/api/docs/pricing",
    "claude": "https://platform.claude.com/docs/en/about-claude/pricing",
}
MODEL_PAGE = "https://developers.openai.com/api/docs/models/"
OPENAI_LONG = 272_000      # "Short context: ≤272K input tokens. Long context: >272K input tokens."
HAIKU_55_LONG = 100_000    # Claude Haiku 5.5 "prompts over 100,000 tokens"
CLAUDE_200K = 200_000      # models whose documented context window is 200K tokens
PICO_PER_MICRO = 1_000_000
UNPRICED_LISTED = 5
BUCKETS = ("input", "cache_read", "cache_write", "output")


class Rates(NamedTuple):
    """USD per million tokens, as integer micro-dollars: 1.25 USD/MTok is 1_250_000."""
    input: int
    cache_read: int
    write_low: int
    write_high: int
    output: int


class Model(NamedTuple):
    provider: str
    model: str
    tiers: tuple          # ((largest prompt in tokens or None, Rates or None), ...); None rates: not published
    source: str


def _usd(text):
    value = Decimal(text) * 1_000_000
    if value != value.to_integral_value() or value < 0:
        raise ValueError(f"Rate {text} is finer than a micro-dollar")
    return int(value)


def openai(input, cached, output, write_30m=None, write_12h=None):
    # Models without a cache-write price bill written tokens as ordinary input (prompt-caching guide).
    return Rates(_usd(input), _usd(cached), _usd(write_30m or input), _usd(write_12h or input), _usd(output))


def anthropic(input, output, write_5m, write_1h, hit):
    return Rates(_usd(input), _usd(hit), _usd(write_5m), _usd(write_1h), _usd(output))


# ============================================================
# Catalog (standard tier, USD per 1M tokens, read on SNAPSHOT)
# ============================================================

def _openai_models():
    page = SOURCES["codex"]
    tiered = {
        # Standard table: short context (≤272K input) then long context; cache writes 30-minute and 12-hour.
        "gpt-6.3-astra": (openai("8.00", "0.40", "40.00", "10.00", "20.00"), openai("16.00", "0.80", "60.00", "20.00", "40.00")),
        "gpt-6.2-astra": (openai("8.00", "0.40", "40.00", "10.00", "20.00"), openai("16.00", "0.80", "60.00", "20.00", "40.00")),
        "gpt-6.2-sol": (openai("2.00", "0.10", "10.00", "2.50", "5.00"), openai("4.00", "0.20", "15.00", "5.00", "10.00")),
        "gpt-6-astra": (openai("10.00", "1.00", "50.00", "12.50", "25.00"), openai("20.00", "2.00", "75.00", "25.00", "50.00")),
        "gpt-6.1-sol": (openai("2.00", "0.10", "10.00", "2.50", "5.00"), openai("4.00", "0.20", "15.00", "5.00", "10.00")),
        "gpt-6.1-terra": (openai("1.00", "0.05", "5.00", "1.25", "2.50"), openai("2.00", "0.10", "7.50", "2.50", "5.00")),
        "gpt-6-luna": (openai("0.10", "0.01", "0.50", "0.125", "0.25"), openai("0.20", "0.02", "0.75", "0.25", "0.50")),
        "gpt-6-sol": (openai("2.00", "0.20", "10.00", "2.50", "5.00"), openai("4.00", "0.40", "15.00", "5.00", "10.00")),
        "gpt-5.6-sol": (openai("5.00", "0.50", "30.00", "6.25", "12.50"), openai("10.00", "1.00", "45.00", "12.50", "25.00")),
        "gpt-5.6-terra": (openai("2.00", "0.20", "12.00", "2.50", "5.00"), openai("4.00", "0.40", "18.00", "5.00", "10.00")),
        "gpt-5.6-luna": (openai("0.20", "0.02", "1.20", "0.25", "0.50"), openai("0.40", "0.04", "1.80", "0.50", "1.00")),
        "gpt-5.5": (openai("5.00", "0.50", "30.00"), openai("10.00", "1.00", "45.00")),
        "gpt-5.4": (openai("2.50", "0.25", "15.00"), openai("5.00", "0.50", "22.50")),
    }
    flat = {
        "gpt-5.4-mini": (openai("0.75", "0.075", "4.50"), page),
        "gpt-5.4-nano": (openai("0.20", "0.02", "1.25"), page),
        "gpt-5.3-codex": (openai("1.75", "0.175", "14.00"), page),
        "gpt-5.2": (openai("1.75", "0.175", "14.00"), page),
        "gpt-5.1": (openai("1.25", "0.125", "10.00"), page),
        # Models no longer on the pricing page; rates from their official model pages.
        "gpt-5": (openai("1.25", "0.125", "10.00"), MODEL_PAGE + "gpt-5"),
        "gpt-5-mini": (openai("0.25", "0.025", "2.00"), MODEL_PAGE + "gpt-5-mini"),
        "gpt-5-nano": (openai("0.05", "0.005", "0.40"), MODEL_PAGE + "gpt-5-nano"),
        "o3": (openai("2.00", "0.50", "8.00"), MODEL_PAGE + "o3"),
        "gpt-5.2-codex": (openai("1.75", "0.175", "14.00"), MODEL_PAGE + "gpt-5.2-codex"),
        "gpt-5.1-codex-max": (openai("1.25", "0.125", "10.00"), MODEL_PAGE + "gpt-5.1-codex-max"),
        "gpt-5.1-codex": (openai("1.25", "0.125", "10.00"), MODEL_PAGE + "gpt-5.1-codex"),
        "gpt-5.1-codex-mini": (openai("0.25", "0.025", "2.00"), MODEL_PAGE + "gpt-5.1-codex-mini"),
        "gpt-5-codex": (openai("1.25", "0.125", "10.00"), MODEL_PAGE + "gpt-5-codex"),
        "codex-mini-latest": (openai("1.50", "0.375", "6.00"), MODEL_PAGE + "codex-mini-latest"),
        "o4-mini": (openai("1.10", "0.275", "4.40"), MODEL_PAGE + "o4-mini"),
    }
    models = {name: Model("codex", name, ((OPENAI_LONG, short), (None, long)), page) for name, (short, long) in tiered.items()}
    models |= {name: Model("codex", name, ((None, rates),), source) for name, (rates, source) in flat.items()}
    return models


def _anthropic_models():
    page = SOURCES["claude"]
    fable_52 = anthropic("8", "40", "10", "16", "0.20")
    fable_51 = anthropic("10", "50", "12.50", "20", "0.25")
    fable_5 = anthropic("10", "50", "12.50", "20", "1")
    opus_55 = anthropic("4", "20", "5", "8", "0.20")
    opus_5 = anthropic("5", "25", "6.25", "10", "0.50")
    opus_41 = anthropic("15", "75", "18.75", "30", "1.50")
    sonnet_55 = anthropic("2", "10", "2.50", "4", "0.10")
    sonnet_46 = anthropic("3", "15", "3.75", "6", "0.30")
    full_window = {
        "claude-fable-5-2": fable_52, "claude-mythos-5-2": fable_52,
        "claude-fable-5-1": fable_51, "claude-mythos-5-1": fable_51,
        "claude-fable-5": fable_5, "claude-mythos-5": fable_5,
        "claude-opus-5-6": opus_55, "claude-opus-5-5": opus_55,
        "claude-opus-5": opus_5, "claude-opus-4-8": opus_5, "claude-opus-4-7": opus_5, "claude-opus-4-6": opus_5,
        "claude-sonnet-5-6": sonnet_55, "claude-sonnet-5-5": sonnet_55,
        "claude-sonnet-5": anthropic("2", "10", "2.50", "4", "0.20"),
        "claude-sonnet-4-6": sonnet_46,
    }
    # Documented 200K context window; the current page publishes no rate for larger prompts.
    window_200k = {
        "claude-opus-4-5-20251101": opus_5, "claude-opus-4-1-20250805": opus_41, "claude-opus-4-20250514": opus_41,
        "claude-sonnet-4-5-20250929": sonnet_46, "claude-sonnet-4-20250514": sonnet_46,
        "claude-haiku-4-5-20251001": anthropic("1", "5", "1.25", "2", "0.10"),
    }
    models = {name: Model("claude", name, ((None, rates),), page) for name, rates in full_window.items()}
    models |= {name: Model("claude", name, ((CLAUDE_200K, rates), (None, None)), page) for name, rates in window_200k.items()}
    models["claude-haiku-5-5"] = Model("claude", "claude-haiku-5-5", (
        (HAIKU_55_LONG, anthropic("0.10", "0.50", "0.125", "0.20", "0.01")),
        (None, anthropic("0.50", "2.50", "0.625", "1", "0.05"))), page)
    return models


CATALOG = {"codex": _openai_models(), "claude": _anthropic_models()}
# Only aliases the official pages name: dated snapshots (OpenAI model pages), "gpt-5.6" (routes to
# GPT-5.6 Sol) and the Claude 4.5 short aliases ("Each alias points to the most recent dated snapshot").
ALIASES = {
    "codex": {"gpt-5-2025-08-07": "gpt-5", "gpt-5-mini-2025-08-07": "gpt-5-mini", "gpt-5-nano-2025-08-07": "gpt-5-nano",
              "gpt-5.1-2025-11-13": "gpt-5.1", "gpt-5.2-2025-12-11": "gpt-5.2", "gpt-5.4-2026-03-05": "gpt-5.4",
              "gpt-5.4-mini-2026-03-17": "gpt-5.4-mini", "gpt-5.4-nano-2026-03-17": "gpt-5.4-nano",
              "gpt-5.5-2026-04-23": "gpt-5.5", "gpt-5.6": "gpt-5.6-sol", "o3-2025-04-16": "o3", "o4-mini-2025-04-16": "o4-mini"},
    "claude": {"claude-opus-4-5": "claude-opus-4-5-20251101", "claude-sonnet-4-5": "claude-sonnet-4-5-20250929",
               "claude-haiku-4-5": "claude-haiku-4-5-20251001"},
}
THRESHOLDS = tuple(sorted({limit for models in CATALOG.values() for model in models.values()
                           for limit, _ in model.tiers if limit is not None}))


def lookup(provider, model):
    models = CATALOG.get(provider, {})
    return models.get(model) or models.get(ALIASES.get(provider, {}).get(model))


def band_sql():
    """SQL band of a record's prompt (all input buckets): how many tier thresholds it exceeds."""
    prompt = "(COALESCE(input,0)+COALESCE(cache_read,0)+COALESCE(cache_write,0))"
    return "(" + "+".join(f"({prompt}>{limit})" for limit in THRESHOLDS) + ")" if THRESHOLDS else "0"


def tier(model, band):
    """Rates for prompts in a band, or None when the documentation publishes none for that size."""
    upper = THRESHOLDS[band] if band < len(THRESHOLDS) else None
    for limit, rates in model.tiers:
        if limit is None or (upper is not None and upper <= limit):
            return rates
    return None


def separate_writes(rates):
    return rates.write_low != rates.input or rates.write_high != rates.input


# ============================================================
# Estimate
# ============================================================

def estimate(groups):
    """Cost of grouped response records.

    Each group has provider, model, derived, band, missing_core (input, cache read or output not
    reported), missing_write (cache writes not reported), responses and the summed token buckets.
    """
    low = high = 0
    parts, parts_high = dict.fromkeys(BUCKETS, 0), dict.fromkeys(BUCKETS, 0)
    agents = {}
    counts = {"responses": 0, "priced": 0, "partial": 0, "unpriced": 0, "derived": 0, "tokens": 0, "unpriced_tokens": 0}
    ranges, partial_reasons, unpriced = set(), set(), {}
    for group in groups:
        tokens = sum(group[name] or 0 for name in ("input", "cache_read", "cache_write", "output"))
        counts["responses"] += group["responses"]
        counts["tokens"] += tokens
        model = lookup(group["provider"], group["model"])
        rates = tier(model, group["band"]) if model else None
        if rates is None:
            counts["unpriced"] += group["responses"]
            counts["unpriced_tokens"] += tokens
            key = (group["provider"], group["model"])
            entry = unpriced.setdefault(key, {"provider": key[0], "model": key[1], "responses": 0, "tokens": 0,
                                              "reason": "no_published_rate" if model is None else "prompt_beyond_published_rates"})
            entry["responses"] += group["responses"]
            entry["tokens"] += tokens
            continue
        # A calculated record can merge several responses, so its true tier may be any lower one.
        floor = model.tiers[0][1] if group["derived"] and model.tiers[0][1] is not None else rates
        if floor is not rates:
            ranges.add("context_tier")
        writes = group["cache_write"] or 0
        if writes and rates.write_low != rates.write_high:
            ranges.add(group["provider"] + "_cache_write_duration")
        group_low = _cost(group, floor, floor.write_low)
        low += group_low
        agents[group["provider"]] = agents.get(group["provider"], 0) + group_low
        for bucket, picos in _bucket_costs(group, floor, floor.write_low).items():
            parts[bucket] += picos
        for bucket, picos in _bucket_costs(group, rates, rates.write_high).items():
            parts_high[bucket] += picos
        high += _cost(group, rates, rates.write_high)
        incomplete = group["missing_core"] or (group["missing_write"] and separate_writes(rates))
        if group["missing_core"]:
            partial_reasons.add("tokens_not_reported")
        elif incomplete:
            partial_reasons.add("cache_writes_not_reported")
        counts["partial" if incomplete else "priced"] += group["responses"]
        counts["derived"] += group["responses"] if group["derived"] else 0
    any_priced = counts["priced"] + counts["partial"] > 0
    empty = counts["responses"] == 0
    return {
        "currency": "USD", "snapshot": SNAPSHOT, "catalog": CATALOG_VERSION,
        "low_micros": _micros(low) if any_priced or empty else None,
        "high_micros": _micros(high) if any_priced or empty else None,
        "complete": counts["partial"] == 0 and counts["unpriced"] == 0,
        **counts, "ranges": sorted(ranges), "partial_reasons": sorted(partial_reasons),
        "unpriced_models": sorted(unpriced.values(), key=lambda item: (-item["tokens"], item["model"] or ""))[:UNPRICED_LISTED],
        "unpriced_model_count": len(unpriced),
        # Splits of low_micros and high_micros; empty when nothing was priced.
        "parts_micros": {name: _micros(value) for name, value in parts.items()} if any_priced else {},
        "parts_high_micros": {name: _micros(value) for name, value in parts_high.items()} if any_priced else {},
        "agents_micros": {name: _micros(value) for name, value in sorted(agents.items())},
    }


def _bucket_costs(group, rates, write_rate):
    """Exact cost of each token bucket in 1e-12 USD: tokens × micro-dollars per million tokens."""
    prices = {"input": rates.input, "cache_read": rates.cache_read, "cache_write": write_rate, "output": rates.output}
    return {bucket: (group[bucket] or 0) * prices[bucket] for bucket in BUCKETS}


def _cost(group, rates, write_rate):
    return sum(_bucket_costs(group, rates, write_rate).values())


def _micros(picos):
    return (picos + PICO_PER_MICRO // 2) // PICO_PER_MICRO


def rate_card(provider, model):
    """Published rates of one model for the model detail, or None when it has none."""
    entry = lookup(provider, model)
    if entry is None:
        return None
    return {"model": entry.model, "source": entry.source, "snapshot": SNAPSHOT,
            "tiers": [{"up_to": limit, "rates": rates._asdict() if rates else None} for limit, rates in entry.tiers]}
