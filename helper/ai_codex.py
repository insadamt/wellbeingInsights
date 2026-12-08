"""Codex rollout parser: one rollout file (.jsonl or .jsonl.zst) to keyed responses and prompts.

Why: implements the counting rules validated in docs/ai-activity-validation.md.
Every key is scoped to a turn or response ID, so a fork, subagent, compressed or
archived copy of the same turn produces the same key and is collapsed by the
importer, which keeps the copy from the earliest session. Only allow-listed
fields are read: no prompt text, paths or tool data is kept. Depends on
ai_sources.py.
"""

from collections import Counter
import json

from ai_sources import UnsupportedCompression, digest, parse_time, rank_time, read_bytes, split_lines, time_fields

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
    # Local Codex logs always report 0 cache writes, so the category is unavailable rather than zero.
    return {"input": uncached, "cache_read": cached, "cache_write": write or None,
            "output": values["output_tokens"], "reasoning": values["reasoning_output_tokens"]}


def running_delta(current, previous):
    """Difference between cumulative totals, or None when the counter went backwards."""
    delta = {field: current[field] - previous[field] for field in USAGE_FIELDS}
    return delta if all(value >= 0 for value in delta.values()) else None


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


# ============================================================
# One rollout
# ============================================================

def parse(path, remote_sessions):
    """Parsed file: {state, reason, session_key, events, diagnostics}. Excluded files carry no events."""
    diagnostics = Counter()
    try:
        lines, incomplete = split_lines(read_bytes(path))
    except UnsupportedCompression:
        return {"state": "unsupported", "reason": "compression", "session_key": "", "events": [], "diagnostics": diagnostics}
    diagnostics["incomplete_tail_lines"] += incomplete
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
        return {"state": "skipped", "reason": "no_session", "session_key": "", "events": [], "diagnostics": diagnostics}
    session_key = digest("codex", "session", meta["id"])
    owner = rank_time(parse_time(meta.get("timestamp"))) + "|" + session_key
    # Excluded sessions still own their turns, so their copies elsewhere are never counted.
    turns = {digest("codex", "turn", r["payload"].get("turn_id")) for r in records if r.get("type") == "turn_context"
             and isinstance(r.get("payload"), dict) and isinstance(r["payload"].get("turn_id"), str)}
    result = {"state": "imported", "reason": "", "session_key": session_key, "owner": owner, "turns": turns,
              "events": [], "diagnostics": diagnostics}
    client = LOCAL_CLIENTS.get(meta.get("originator"))
    reason = "remote_host" if session_key in remote_sessions else None if client else "unknown_client"
    if reason:
        return result | {"state": "excluded", "reason": reason}
    session = {"key": session_key, "kind": session_kind(meta), "client": client, "rank": owner}
    return result | {"events": walk(records, session, diagnostics)}


def walk(records, session, diagnostics):
    turn, previous_total, fallback_index = None, None, Counter()
    has_items = any(isinstance(r.get("payload"), dict) and r["payload"].get("type") == "item_completed" for r in records)
    candidates, response_turns, models, efforts = [], set(), {}, {}
    for line, record in enumerate(records):
        kind = record.get("type")
        payload = record.get("payload") if isinstance(record.get("payload"), dict) else {}
        payload_type = payload.get("type")
        stamp = parse_time(record.get("timestamp"))
        if kind not in KNOWN_TYPES:
            diagnostics["unknown_record_types"] += 1
            continue
        if kind == "turn_context":
            turn = payload.get("turn_id") or turn
            models[turn], efforts[turn] = payload.get("model"), payload.get("effort")
        elif kind == "token_usage_record":
            values = usage_values(payload.get("usage"))
            response_id = payload.get("response_id")
            if values is None or not isinstance(response_id, str) or stamp is None:
                diagnostics["invalid_usage_records"] += 1
                continue
            owner = payload.get("turn_id") or turn
            response_turns.add(owner)
            candidates.append(("response", ("id", response_id), stamp, owner, normalized(values, diagnostics), 0, line))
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
            previous_total = current
            key = ("running", turn, current["total_tokens"])
            candidates.append(("response", key, stamp, turn, normalized(delta, diagnostics), 1, line))
        elif payload_type == "item_completed":
            item = payload.get("item") if isinstance(payload.get("item"), dict) else {}
            owner = payload.get("turn_id") or turn
            if item.get("type") == "UserMessage" and stamp is not None:
                candidates.append(("prompt", ("item", owner, item.get("id")), stamp, owner, None, 0, line))
        elif kind == "response_item" and payload_type == "message" and payload.get("role") == "user" and not has_items:
            # Older rollouts without typed items: injected context arrives as tagged user messages.
            texts = [part.get("text", "") for part in payload.get("content") or []
                     if isinstance(part, dict) and part.get("type") == "input_text"]
            first = texts[0].lstrip() if texts else ""
            if first and not first.startswith(INJECTED_PREFIXES) and stamp is not None:
                fallback_index[turn] += 1
                candidates.append(("prompt", ("message", turn, fallback_index[turn]), stamp, turn, None, 1, line))
    return events(candidates, response_turns, models, efforts, session, diagnostics)


def events(candidates, response_turns, models, efforts, session, diagnostics):
    result = []
    for name, key, stamp, turn, tokens, derived, line in candidates:
        if turn is None:
            diagnostics["records_before_first_turn"] += 1
            continue
        # A turn with per-response records never also counts its running totals.
        if key[0] == "running" and turn in response_turns:
            diagnostics["running_totals_superseded"] += 1
            continue
        if name == "prompt" and session["kind"] != "main":
            continue
        ts_ms, day, hour = time_fields(stamp)
        tokens = tokens or {}
        result.append({
            "provider": "codex", "kind": name, "key": digest("codex", *key), "session_key": session["key"],
            "session_kind": session["kind"], "scope": digest("codex", "turn", turn),
            "rank": f"{session['rank']}|{rank_time(stamp)}|{line:09d}",
            "ts_ms": ts_ms, "day": day, "hour": hour,
            "model": (models.get(turn) or "unknown") if name == "response" else None,
            "client": session["client"], "effort": efforts.get(turn) if name == "response" else None,
            "input": tokens.get("input"), "cache_read": tokens.get("cache_read"),
            "cache_write": tokens.get("cache_write"), "output": tokens.get("output"),
            "reasoning": tokens.get("reasoning"), "derived": derived,
        })
    return result
