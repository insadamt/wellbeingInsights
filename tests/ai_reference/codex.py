"""Codex reference rules: rollouts (.jsonl and .jsonl.zst) to keyed sessions, prompts and responses.

Why: an independent, whole-file implementation of the documented counting rules,
used to validate the production importer against real local history. Depends on
common.py, rollout files under each CODEX_HOME, and (read-only) sqlite/codex.db
for the remote-thread exclusion list.
"""

from collections import Counter
import json
from pathlib import Path

from .common import UnsupportedCompression, connect_read_only, parse_time, read_bytes, split_lines

LOCAL_CLIENTS = {
    "Codex Desktop": "desktop", "codex_work_desktop": "desktop", "codex_vscode": "vscode",
    "codex-tui": "cli", "codex_cli_rs": "cli", "codex_exec": "cli",
}
KNOWN_TYPES = {"session_meta", "turn_context", "token_usage_record", "event_msg", "response_item",
               "world_state", "compacted", "inter_agent_communication_metadata", "retained_context",
               "realtime_item"}
INJECTED_PREFIXES = ("<", "# AGENTS.md instructions")
USAGE_FIELDS = ("input_tokens", "cached_input_tokens", "cache_write_input_tokens", "output_tokens",
                "reasoning_output_tokens", "total_tokens")


# ============================================================
# Discovery
# ============================================================

def discover_homes(home):
    """~/.codex plus sibling ~/.codex* homes that contain session history."""
    candidates = [Path(home) / ".codex", *sorted(Path(home).glob(".codex-*"))]
    return [path for path in candidates if (path / "sessions").is_dir() or (path / "archived_sessions").is_dir()]


def rollout_files(codex_home):
    codex_home = Path(codex_home)
    files = list(codex_home.glob("sessions/**/rollout-*.jsonl")) + list(codex_home.glob("sessions/**/rollout-*.jsonl.zst"))
    files += list(codex_home.glob("archived_sessions/rollout-*.jsonl")) + list(codex_home.glob("archived_sessions/rollout-*.jsonl.zst"))
    return sorted(files)


def remote_threads(codex_home, diagnostics):
    """Thread IDs the Desktop catalog lists under a non-local host. Missing catalog means none known."""
    path = Path(codex_home) / "sqlite" / "codex.db"
    if not path.exists():
        return set()
    try:
        db = connect_read_only(path)
        try:
            return {row[0] for row in db.execute("SELECT thread_id FROM local_thread_catalog WHERE host_id != 'local'")}
        finally:
            db.close()
    except Exception:
        diagnostics["remote_catalog_unreadable"] += 1
        return set()


# ============================================================
# Token semantics
# ============================================================

def usage_values(usage):
    if not isinstance(usage, dict):
        return None
    values = {}
    for field in USAGE_FIELDS:
        value = usage.get(field, 0)
        if type(value) is not int or value < 0:
            return None
        values[field] = value
    return values


def normalized(values, diagnostics):
    """Codex input includes cached and cache-write tokens; output includes reasoning."""
    cached, write = values["cached_input_tokens"], values["cache_write_input_tokens"]
    uncached = values["input_tokens"] - cached - write
    if uncached < 0:
        diagnostics["cached_exceeds_input"] += 1
        uncached = 0
    if write:
        diagnostics["codex_cache_write_nonzero"] += 1
    return {"input": uncached, "cache_read": cached, "cache_write": write or None,
            "output": values["output_tokens"], "reasoning": values["reasoning_output_tokens"]}


def running_delta(current, previous):
    """Difference between cumulative totals, or None when the counter went backwards."""
    delta = {field: current[field] - previous[field] for field in USAGE_FIELDS}
    return delta if all(value >= 0 for value in delta.values()) else None


# ============================================================
# One rollout file
# ============================================================

def session_kind(meta):
    source, thread_source = meta.get("source"), meta.get("thread_source")
    if isinstance(source, dict) and "subagent" in source:
        detail = source["subagent"]
        guardian = isinstance(detail, dict) and detail.get("other") == "guardian"
        return "review" if guardian or thread_source == "guardian_review" else "subagent"
    if thread_source == "guardian_review":
        return "review"
    if thread_source == "subagent":
        return "subagent"
    return "main"


def read_rollout(path, file_index, diagnostics):
    try:
        lines, incomplete_tail = split_lines(read_bytes(path))
    except UnsupportedCompression:
        diagnostics["unsupported_compressed_files"] += 1
        return None
    except OSError:
        diagnostics["unreadable_files"] += 1
        return None
    diagnostics["incomplete_tail_lines"] += incomplete_tail
    records = []
    for raw in lines:
        try:
            record = json.loads(raw)
        except ValueError:
            diagnostics["malformed_lines"] += 1
            continue
        if isinstance(record, dict):
            records.append(record)
        else:
            diagnostics["malformed_lines"] += 1
    meta = next((r["payload"] for r in records if r.get("type") == "session_meta" and isinstance(r.get("payload"), dict)), None)
    if not meta or not isinstance(meta.get("id"), str):
        diagnostics["files_without_session_meta"] += 1
        return None
    session = {"id": meta["id"], "kind": session_kind(meta), "originator": meta.get("originator"),
               "start": parse_time(meta.get("timestamp")), "turns": set(), "candidates": [],
               "models": {}, "efforts": {}, "record_base": None, "record_total": None, "running_total": None}
    walk_records(records, session, file_index, diagnostics)
    return session


def walk_records(records, session, file_index, diagnostics):
    turn, previous_total, fallback_index = None, None, Counter()
    has_items = any(isinstance(r.get("payload"), dict) and r["payload"].get("type") == "item_completed" for r in records)
    response_turns = set()
    for line, record in enumerate(records):
        kind = record.get("type")
        payload = record.get("payload") if isinstance(record.get("payload"), dict) else {}
        payload_type = payload.get("type")
        stamp = parse_time(record.get("timestamp"))
        order = (file_index, line)
        if kind not in KNOWN_TYPES:
            diagnostics[f"unknown_record_type:{kind}"] += 1
            continue
        if kind == "turn_context":
            turn = payload.get("turn_id") or turn
            session["turns"].add(turn)
            session["models"][turn] = payload.get("model")
            session["efforts"][turn] = payload.get("effort")
        elif kind == "token_usage_record":
            values = usage_values(payload.get("usage"))
            response_id = payload.get("response_id")
            if values is None or not isinstance(response_id, str) or stamp is None:
                diagnostics["invalid_usage_records"] += 1
                continue
            owner_turn = payload.get("turn_id") or turn
            response_turns.add(owner_turn)
            session["candidates"].append(("response", ("id", response_id), stamp, owner_turn, normalized(values, diagnostics), False, order))
            thread = usage_values(payload.get("thread_token_usage"))
            if thread:
                if session["record_base"] is None:
                    session["record_base"] = thread["total_tokens"] - values["total_tokens"]
                session["record_total"] = thread["total_tokens"]
        elif payload_type == "token_count":
            info = payload.get("info")
            current = usage_values(info.get("total_token_usage")) if isinstance(info, dict) else None
            last = usage_values(info.get("last_token_usage")) if isinstance(info, dict) else None
            if current is None or last is None or stamp is None:
                diagnostics["token_count_without_usage"] += 1
                continue
            if previous_total is not None and current["total_tokens"] == previous_total["total_tokens"]:
                diagnostics["repeated_running_total"] += 1
                continue
            delta = running_delta(current, previous_total) if previous_total is not None else last
            if delta is None:
                diagnostics["running_total_reset"] += 1
                delta = last
            if previous_total is None and current["total_tokens"] > last["total_tokens"]:
                diagnostics["sessions_with_carried_over_total"] += 1
                diagnostics["carried_over_tokens"] += current["total_tokens"] - last["total_tokens"]
            previous_total = current
            # Growth reported by Codex in this file: segment increases plus each fresh segment's first response.
            session["running_total"] = (session["running_total"] or 0) + delta["total_tokens"]
            key = ("running", session["id"], turn, current["total_tokens"])
            session["candidates"].append(("response", key, stamp, turn, normalized(delta, diagnostics), True, order))
        elif payload_type == "item_completed":
            item = payload.get("item") if isinstance(payload.get("item"), dict) else {}
            if item.get("type") == "UserMessage" and stamp is not None:
                key = ("item", session["id"], item.get("id"))
                session["candidates"].append(("prompt", key, stamp, payload.get("turn_id") or turn, None, False, order))
        elif kind == "response_item" and payload_type == "message" and payload.get("role") == "user" and not has_items:
            # Older rollouts without typed items: injected context arrives as tagged user messages.
            texts = [part.get("text", "") for part in payload.get("content") or [] if isinstance(part, dict) and part.get("type") == "input_text"]
            first = texts[0].lstrip() if texts else ""
            if first and not first.startswith(INJECTED_PREFIXES) and stamp is not None:
                fallback_index[turn] += 1
                key = ("message", session["id"], turn, fallback_index[turn])
                session["candidates"].append(("prompt", key, stamp, turn, None, True, order))
    # A turn with per-response records never also counts its running totals.
    kept = []
    for candidate in session["candidates"]:
        if candidate[1][0] == "running" and candidate[3] in response_turns:
            diagnostics["running_totals_superseded"] += 1
            continue
        kept.append(candidate)
    session["candidates"] = kept


# ============================================================
# All homes
# ============================================================

def count(homes, tally):
    """Read every rollout, then keep each turn only in the earliest session that contains it."""
    diagnostics = tally.diagnostics
    remote, sessions = set(), []
    for home in homes:
        remote |= remote_threads(home, diagnostics)
        for path in rollout_files(home):
            diagnostics["files"] += 1
            diagnostics["compressed_files"] += path.suffix == ".zst"
            session = read_rollout(path, len(sessions), diagnostics)
            if session:
                sessions.append(session)
    owners = {}
    for session in sessions:
        mark = (session["start"].isoformat() if session["start"] else "~", session["id"])
        for turn in session["turns"]:
            owners[turn] = min(owners.get(turn, mark), mark)
    thread_totals, inherited = {}, Counter()
    for session in sessions:
        client = LOCAL_CLIENTS.get(session["originator"])
        reason = "remote_host" if session["id"] in remote else None if client else "unknown_client"
        if reason:
            diagnostics[f"excluded_session_files:{reason}"] += 1
            diagnostics[f"excluded_events:{reason}"] += len(session["candidates"])
            continue
        mark = (session["start"].isoformat() if session["start"] else "~", session["id"])
        tally.session(session["id"], session["kind"], client, session["start"])
        # Codex's own cumulative thread total: per-response records when present, else the running counter.
        own_total = (session["record_total"] - session["record_base"]) if session["record_total"] is not None else session["running_total"]
        if own_total is not None:
            thread_totals[session["id"]] = max(thread_totals.get(session["id"], 0), own_total)
        for name, key, stamp, turn, tokens, derived, order in session["candidates"]:
            if turn is None:
                diagnostics["records_before_first_turn"] += 1
                continue
            if owners.get(turn, mark) != mark:
                diagnostics[f"inherited_{name}s_skipped"] += 1
                if name == "response":
                    inherited[session["id"]] += sum(tokens.get(field) or 0 for field in ("input", "cache_read", "cache_write", "output"))
                continue
            if name == "response":
                tally.response(("codex",) + key, stamp, session["id"], session["models"].get(turn), tokens, derived, order,
                               client=client, effort=session["efforts"].get(turn))
            elif session["kind"] == "main":
                tally.prompt(("codex",) + key, stamp, session["id"], derived, order)
    inheriting = set()
    for session in sessions:
        mark = (session["start"].isoformat() if session["start"] else "~", session["id"])
        if any(owners.get(turn) != mark for turn in session["turns"]):
            inheriting.add(session["id"])
    kinds = Counter(next(s["kind"] for s in sessions if s["id"] == sid) for sid in inheriting)
    return {"thread_totals": thread_totals, "inheriting_sessions": inheriting, "inherited_tokens": inherited,
            "inheriting_kinds": dict(kinds)}
