"""Compare the archive's imported AI usage with the independent Phase 1 reference counter.

Why: the importer must reproduce the reference for every local day, week,
month, year and all time. This module summarizes `ai_records` in the
reference's own summary shape and lists every difference. Used by
tests/test_ai_import.py on synthetic homes and by the real-data command below.
Output contains only aggregates and dates.

Usage: XDG_STATE_HOME=<disposable dir> python3 -m tests.ai_parity [--home DIR]
"""

import argparse
from collections import defaultdict
import json
from pathlib import Path
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))

from tests.ai_reference import claude, codex
from tests.ai_reference.common import TOKEN_FIELDS, Tally, period_keys

DAY_FIELDS = ("prompts", "prompts_derived", "responses", "responses_derived", "sessions", "tokens", "tokens_derived")


def _tokens(rows):
    result = {field: (sum(row[field] for row in rows if row[field] is not None)
                      if any(row[field] is not None for row in rows) else None) for field in TOKEN_FIELDS}
    result["total"] = sum(result[field] or 0 for field in ("input", "cache_read", "cache_write", "output"))
    return result


def archive_summary(db, provider):
    rows = [dict(row) for row in db.execute("SELECT * FROM ai_records WHERE provider=?", (provider,))]
    days = defaultdict(lambda: {"prompts": 0, "prompts_derived": 0, "responses": 0, "responses_derived": 0,
                                "sessions": set(), "direct": [], "derived": []})
    models = defaultdict(list)
    for row in rows:
        day = days[row["day"]]
        suffix = "_derived" if row["derived"] else ""
        day[row["kind"] + "s" + suffix] += 1
        if row["session_kind"] == "main":
            day["sessions"].add(row["session_key"])
        if row["kind"] == "response":
            day["derived" if row["derived"] else "direct"].append(row)
            models[row["model"]].append(row)
    periods = defaultdict(lambda: defaultdict(set))
    for date, value in days.items():
        for session in value["sessions"]:
            periods["day"][date].add(session)
            for kind, key in period_keys(date).items():
                periods[kind][key].add(session)
    responses = [row for row in rows if row["kind"] == "response"]
    return {
        "sessions": len(periods["all"]["all"]),
        "prompts": sum(day["prompts"] for day in days.values()),
        "prompts_derived": sum(day["prompts_derived"] for day in days.values()),
        "responses": sum(day["responses"] for day in days.values()),
        "responses_derived": sum(day["responses_derived"] for day in days.values()),
        "tokens": _tokens(responses),
        "tokens_direct": _tokens([row for row in responses if not row["derived"]]),
        "tokens_derived": _tokens([row for row in responses if row["derived"]]),
        "days": {date: {"prompts": value["prompts"], "prompts_derived": value["prompts_derived"],
                        "responses": value["responses"], "responses_derived": value["responses_derived"],
                        "sessions": len(value["sessions"]), "tokens": _tokens(value["direct"]),
                        "tokens_derived": _tokens(value["derived"])} for date, value in sorted(days.items())},
        "sessions_by_period": {kind: {key: len(ids) for key, ids in sorted(groups.items())} for kind, groups in periods.items()},
        "models": {model: {"responses": len(items), "tokens": _tokens(items)} for model, items in sorted(models.items())},
    }


def reference_summaries(home, zone=None):
    codex_tally, claude_tally = Tally("codex", zone=zone), Tally("claude", zone=zone)
    codex.count(codex.discover_homes(home), codex_tally)
    claude.count([Path(home) / ".claude"], claude_tally)
    return {"codex": codex_tally.summary(), "claude": claude_tally.summary()}


def differences(ours, theirs):
    """Every metric that differs, as (where, ours, reference)."""
    found = []
    for field in ("sessions", "prompts", "prompts_derived", "responses", "responses_derived", "tokens",
                  "tokens_direct", "tokens_derived", "sessions_by_period"):
        if ours[field] != theirs[field]:
            found.append((field, ours[field], theirs[field]))
    for date in sorted(set(ours["days"]) | set(theirs["days"])):
        mine, reference = ours["days"].get(date, {}), theirs["days"].get(date, {})
        for field in DAY_FIELDS:
            if mine.get(field) != reference.get(field):
                found.append((f"{date}.{field}", mine.get(field), reference.get(field)))
    reference_models = {model: {"responses": value["responses"], "tokens": value["tokens"]}
                        for model, value in theirs["models"].items()}
    if ours["models"] != reference_models:
        found.append(("models", ours["models"], reference_models))
    return found


def main(argv=None):
    from store import archive_path, connect
    import ai_import
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--home", default=str(Path.home()))
    args = parser.parse_args(argv)
    db = connect(archive_path())
    started = time.monotonic()
    first = ai_import.run(db, args.home)
    first_seconds = round(time.monotonic() - started, 1)
    started = time.monotonic()
    second = ai_import.run(db, args.home)
    second_seconds = round(time.monotonic() - started, 1)
    reference = reference_summaries(args.home)
    report = {"first_import": dict(first, seconds=first_seconds), "second_import": dict(second, seconds=second_seconds)}
    for provider in ("codex", "claude"):
        ours = archive_summary(db, provider)
        found = differences(ours, reference[provider])
        report[provider] = {"sessions": ours["sessions"], "prompts": ours["prompts"], "responses": ours["responses"],
                            "responses_derived": ours["responses_derived"], "tokens": ours["tokens"],
                            "days": len(ours["days"]), "differences": len(found), "first_differences": found[:10]}
    db.close()
    print(json.dumps(report, indent=2, default=str))
    return report


if __name__ == "__main__":
    main()
