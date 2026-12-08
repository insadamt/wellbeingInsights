"""Command-line reference report: recount local Codex and Claude Code history and cross-check it.

Why: produces the real-data baseline for AI Activity validation, compares it with
each agent's own cumulative totals, and confirms that no source was modified.
Depends on codex.py, claude.py and common.py. Output contains only aggregates,
dates and model names: no IDs, paths, prompts or responses.

Usage: python3 -m tests.ai_reference.report [--json out.json] [--codex-home DIR ...] [--claude-dir DIR ...]
"""

import argparse
from collections import defaultdict
import json
from pathlib import Path
import time

from . import claude, codex
from .common import Tally, connect_read_only, file_state


# ============================================================
# Cross-checks against the agents' own totals
# ============================================================

def session_totals(tally):
    totals = defaultdict(int)
    for event in tally.responses.values():
        tokens = event["tokens"]
        totals[event["session"]] += sum(tokens.get(field) or 0 for field in ("input", "cache_read", "cache_write", "output"))
    return totals


def compare(ours, theirs, label):
    """Per-session comparison of our token totals with an agent-reported total."""
    result = {"label": label, "sessions": 0, "exact": 0, "within_0_5_percent": 0, "larger": 0,
              "ours": 0, "theirs": 0}
    for session, expected in theirs.items():
        if session not in ours or not expected:
            continue
        actual = ours[session]
        result["sessions"] += 1
        result["ours"] += actual
        result["theirs"] += expected
        difference = abs(actual - expected) / expected
        result["exact" if actual == expected else "within_0_5_percent" if difference <= 0.005 else "larger"] += 1
    if result["theirs"]:
        result["difference_percent"] = round((result["ours"] - result["theirs"]) / result["theirs"] * 100, 4)
    return result


def codex_checks(tally, extra, homes):
    ours = session_totals(tally)
    own = extra["thread_totals"]
    inheriting = extra["inheriting_sessions"]
    checks = [compare(ours, {k: v for k, v in own.items() if k not in inheriting}, "growth reported in the rollout (non-inheriting)"),
              # Subagent rollouts report growth either for their own turns or including copied parent turns.
              compare({k: v if v == own.get(k) else v + extra["inherited_tokens"].get(k, 0) for k, v in ours.items()},
                      {k: v for k, v in own.items() if k in inheriting},
                      "growth reported in the rollout (subagent/review, own or own + inherited)")]
    for home in homes:
        path = Path(home) / "state_5.sqlite"
        if not path.exists():
            continue
        db = connect_read_only(path)
        try:
            index = {row[0]: row[1] for row in db.execute("SELECT id, tokens_used FROM threads WHERE tokens_used > 0")}
        finally:
            db.close()
        checks.append(compare(ours, {k: v for k, v in index.items() if k not in inheriting},
                              f"state_5 tokens_used ({Path(home).name}, non-fork)"))
    return checks


def claude_checks(tally, extra):
    """cost-state reports per-model totals for one session process, subagents included."""
    ours = defaultdict(lambda: defaultdict(lambda: [0, 0, 0, 0]))
    for event in tally.responses.values():
        session_id = event["session"][1]
        t = event["tokens"]
        row = ours[session_id][event["model"]]
        for index, field in enumerate(("input", "output", "cache_read", "cache_write")):
            row[index] += t.get(field) or 0
    rows = []
    for session_id, usage in extra.get("cost_state", {}).items():
        for model, value in usage.items():
            theirs = [value.get("inputTokens", 0), value.get("outputTokens", 0),
                      value.get("cacheReadInputTokens", 0), value.get("cacheCreationInputTokens", 0)]
            rows.append({"model": model, "theirs": theirs, "ours": ours[session_id][model],
                         "match": theirs == ours[session_id][model]})
    return {"label": "cost-state per session and model (input, output, cache read, cache write)",
            "compared": len(rows), "matching": sum(row["match"] for row in rows),
            "differences": [row for row in rows if not row["match"]]}


# ============================================================
# Read-only verification
# ============================================================

def snapshot(paths):
    return {str(path): file_state(path) for path in paths}


def watched_paths(codex_homes, claude_dirs):
    paths = []
    for home in codex_homes:
        paths += codex.rollout_files(home)
        paths += [Path(home) / name for name in ("state_5.sqlite", "state_5.sqlite-wal", "sqlite/codex.db", "sqlite/codex.db-wal")]
    for config_dir in claude_dirs:
        paths += claude.transcript_files(config_dir)
    return paths


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--json", help="write the full report to this file")
    parser.add_argument("--home", default=str(Path.home()))
    parser.add_argument("--codex-home", action="append", help="override Codex home discovery")
    parser.add_argument("--claude-dir", action="append", help="override the Claude config directory")
    args = parser.parse_args(argv)
    codex_homes = [Path(p) for p in args.codex_home] if args.codex_home else codex.discover_homes(args.home)
    claude_dirs = [Path(p) for p in args.claude_dir] if args.claude_dir else [Path(args.home) / ".claude"]
    paths = watched_paths(codex_homes, claude_dirs)
    before = snapshot(paths)
    started = time.monotonic()
    codex_tally, claude_tally = Tally("codex"), Tally("claude")
    codex_extra = codex.count(codex_homes, codex_tally)
    claude_extra = claude.count(claude_dirs, claude_tally)
    elapsed = round(time.monotonic() - started, 1)
    after = snapshot(paths)
    changed = [path for path in paths if before[str(path)] != after[str(path)]]
    report = {
        "elapsed_seconds": elapsed,
        "sources": {"codex_homes": len(codex_homes), "claude_dirs": len(claude_dirs)},
        "codex": codex_tally.summary(), "claude": claude_tally.summary(),
        "inheriting_sessions": codex_extra["inheriting_kinds"],
        "cross_checks": {"codex": codex_checks(codex_tally, codex_extra, codex_homes),
                         "claude": claude_checks(claude_tally, claude_extra)},
        # Live agents keep appending to their newest logs; anything else changing would be a fault.
        "sources_changed_during_run": {"count": len(changed),
                                       "sqlite": sum(1 for path in changed if "sqlite" in path.name or path.suffix == ".db"),
                                       "logs": sum(1 for path in changed if path.suffix in (".jsonl", ".zst"))},
    }
    if args.json:
        Path(args.json).write_text(json.dumps(report, indent=2, default=str))
    print(json.dumps({key: report[key] for key in ("elapsed_seconds", "sources_changed_during_run")}, default=str))
    for provider in ("codex", "claude"):
        data = report[provider]
        print(provider, {key: data[key] for key in ("sessions", "prompts", "prompts_derived", "responses",
                                                     "responses_derived", "first_day", "last_day")})
        print("  tokens", data["tokens"])
        print("  diagnostics", data["diagnostics"])
    print(json.dumps(report["cross_checks"], default=str))
    return report


if __name__ == "__main__":
    main()
