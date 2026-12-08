"""Shared tallies, file readers and period helpers for the AI Activity reference counter.

Why: every provider rule produces the same keyed events (sessions, prompts,
responses), and the same aggregation must apply to both providers. Depends on
the standard library; compressed logs need compression.zstd or the zstd command.
"""

from collections import Counter, defaultdict
import datetime as dt
from pathlib import Path
import shutil
import sqlite3
import subprocess

try:
    from compression import zstd as _zstd
except ImportError:  # Python < 3.14
    _zstd = None

TOKEN_FIELDS = ("input", "cache_read", "cache_write", "output", "reasoning")


# ============================================================
# Reading sources without modifying them
# ============================================================

class UnsupportedCompression(Exception):
    pass


def read_bytes(path):
    """Whole decompressed file content. Original files are only opened for reading."""
    path = Path(path)
    data = path.read_bytes()
    if path.suffix != ".zst":
        return data
    if _zstd is not None:
        return _zstd.decompress(data)
    if shutil.which("zstd"):
        return subprocess.run(["zstd", "-dcq"], input=data, capture_output=True, check=True).stdout
    raise UnsupportedCompression(str(path))


def split_lines(data):
    """Complete lines plus whether the last line was cut off (still being written)."""
    lines = data.split(b"\n")
    incomplete_tail = bool(lines and lines[-1].strip())
    if incomplete_tail:
        lines = lines[:-1]
    return [line for line in lines if line.strip()], incomplete_tail


def connect_read_only(path):
    """SQLite connection that cannot write the database; WAL readers still use the -shm index."""
    db = sqlite3.connect(Path(path).absolute().as_uri() + "?mode=ro", uri=True, timeout=5)
    db.execute("PRAGMA query_only = ON")
    return db


def file_state(path):
    path = Path(path)
    return (path.stat().st_size, path.stat().st_mtime_ns) if path.exists() else None


# ============================================================
# Time
# ============================================================

def parse_time(value):
    if not isinstance(value, str) or not value:
        return None
    try:
        stamp = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return stamp if stamp.tzinfo else None


def local_day(stamp, zone=None):
    return stamp.astimezone(zone).date().isoformat()


def period_keys(day):
    """Week (ISO, Monday first), month, year and lifetime keys for one local day."""
    date = dt.date.fromisoformat(day)
    year, week, _ = date.isocalendar()
    return {"week": f"{year}-W{week:02d}", "month": day[:7], "year": day[:4], "all": "all"}


# ============================================================
# Keyed events and aggregation
# ============================================================

class Tally:
    """Keyed events for one provider. The earliest occurrence of a key owns it."""

    def __init__(self, provider, zone=None):
        self.provider = provider
        self.zone = zone
        self.sessions = {}
        self.responses = {}
        self.prompts = {}
        self.diagnostics = Counter()

    def session(self, key, kind, client, start):
        known = self.sessions.get(key)
        if not known or (start and (not known["start"] or start < known["start"])):
            self.sessions[key] = {"kind": kind, "client": client, "start": start}

    def _keep(self, table, key, event, duplicate_label):
        known = table.get(key)
        if known is None:
            table[key] = event
            return
        self.diagnostics[duplicate_label] += 1
        if (event["stamp"], event["order"]) < (known["stamp"], known["order"]):
            table[key] = event

    def response(self, key, stamp, session, model, tokens, derived, order, client="", effort=None):
        event = {"stamp": stamp, "order": order, "session": session, "model": model or "unknown",
                 "tokens": tokens, "derived": derived, "client": client, "effort": effort}
        self._keep(self.responses, key, event, "duplicate_response_collapsed")

    def prompt(self, key, stamp, session, derived, order):
        event = {"stamp": stamp, "order": order, "session": session, "derived": derived}
        self._keep(self.prompts, key, event, "duplicate_prompt_collapsed")

    def summary(self):
        return summarize(self)


def _blank_tokens():
    return {field: 0 for field in TOKEN_FIELDS} | {f"{field}_reported": 0 for field in TOKEN_FIELDS}


def _add_tokens(target, tokens):
    for field in TOKEN_FIELDS:
        value = tokens.get(field)
        if value is not None:
            target[field] += value
            target[f"{field}_reported"] += 1


def _finish_tokens(target):
    """Unreported categories become None rather than zero."""
    result = {}
    for field in TOKEN_FIELDS:
        result[field] = target[field] if target[f"{field}_reported"] else None
    result["total"] = sum(result[field] or 0 for field in ("input", "cache_read", "cache_write", "output"))
    return result


def summarize(tally):
    main = {key for key, info in tally.sessions.items() if info["kind"] == "main"}
    days = defaultdict(lambda: {"prompts": 0, "prompts_derived": 0, "responses": 0, "responses_derived": 0,
                                "tokens": _blank_tokens(), "tokens_derived": _blank_tokens()})
    session_days = defaultdict(set)
    models = defaultdict(lambda: {"responses": 0, "tokens": _blank_tokens()})
    clients, efforts, kinds = Counter(), Counter(), Counter()
    totals = {"prompts": 0, "prompts_derived": 0, "responses": 0, "responses_derived": 0,
              "tokens": _blank_tokens(), "tokens_direct": _blank_tokens(), "tokens_derived": _blank_tokens()}
    for event in tally.prompts.values():
        day = local_day(event["stamp"], tally.zone)
        if event["session"] in main:
            session_days[event["session"]].add(day)
        if event["session"] not in main:
            continue
        label = "prompts_derived" if event["derived"] else "prompts"
        days[day][label] += 1
        totals[label] += 1
    for event in tally.responses.values():
        day = local_day(event["stamp"], tally.zone)
        session = tally.sessions.get(event["session"], {})
        if event["session"] in main:
            session_days[event["session"]].add(day)
        derived = event["derived"]
        days[day]["responses_derived" if derived else "responses"] += 1
        _add_tokens(days[day]["tokens_derived" if derived else "tokens"], event["tokens"])
        totals["responses_derived" if derived else "responses"] += 1
        _add_tokens(totals["tokens"], event["tokens"])
        _add_tokens(totals["tokens_derived" if derived else "tokens_direct"], event["tokens"])
        models[event["model"]]["responses"] += 1
        _add_tokens(models[event["model"]]["tokens"], event["tokens"])
        clients[event["client"] or session.get("client") or "unknown"] += 1
        efforts[event["effort"] or "not reported"] += 1
        kinds[session.get("kind", "unknown")] += 1
    periods = defaultdict(lambda: defaultdict(set))
    for session, active in session_days.items():
        for day in active:
            periods["day"][day].add(session)
            for kind, key in period_keys(day).items():
                periods[kind][key].add(session)
    return {
        "provider": tally.provider,
        "sessions": len(session_days),
        "prompts": totals["prompts"], "prompts_derived": totals["prompts_derived"],
        "responses": totals["responses"], "responses_derived": totals["responses_derived"],
        "tokens": _finish_tokens(totals["tokens"]),
        "tokens_direct": _finish_tokens(totals["tokens_direct"]),
        "tokens_derived": _finish_tokens(totals["tokens_derived"]),
        "first_day": min(days) if days else None, "last_day": max(days) if days else None,
        "days": {day: {**{k: v for k, v in value.items() if not k.startswith("tokens")},
                       "sessions": len(periods["day"].get(day, ())),
                       "tokens": _finish_tokens(value["tokens"]),
                       "tokens_derived": _finish_tokens(value["tokens_derived"])}
                 for day, value in sorted(days.items())},
        "sessions_by_period": {kind: {key: len(ids) for key, ids in sorted(groups.items())}
                               for kind, groups in periods.items()},
        "models": {model: {"responses": value["responses"], "tokens": _finish_tokens(value["tokens"])}
                   for model, value in sorted(models.items())},
        "responses_by_client": dict(clients), "responses_by_effort": dict(efforts),
        "responses_by_session_kind": dict(kinds),
        "session_kinds": dict(Counter(info["kind"] for info in tally.sessions.values())),
        "diagnostics": dict(sorted(tally.diagnostics.items())),
    }
