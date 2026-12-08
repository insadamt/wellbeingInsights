"""Claude Code transcript parser: one project transcript to keyed responses and prompts.

Why: implements the counting rules validated in docs/ai-activity-validation.md.
Responses are keyed by requestId (rows of one response are merged) and prompts
by the human row's uuid, so fork and continuation copies collapse in the
importer. Message text is inspected only to recognise command wrappers in
transcripts that predate the explicit origin marker, and is never returned.
Depends on ai_sources.py.
"""

from collections import Counter
import json
from pathlib import Path
import re

from ai_sources import digest, parse_time, rank_time, split_lines, time_fields

LOCAL_ENTRYPOINTS = {"cli", "claude-vscode", "claude-desktop", "sdk-ts", "sdk-py", "sdk-cli"}
WRAPPERS = re.compile(r"^\s*<(command-name|command-message|command-args|local-command-[a-z]+|bash-input|"
                      r"bash-stdout|bash-stderr|system-reminder|task-notification)\b")
SYNTHETIC_MODEL = "<synthetic>"


# ============================================================
# Row rules
# ============================================================

def tokens(usage, diagnostics):
    """Claude input excludes cache; output includes thinking, reported separately when present."""
    if not isinstance(usage, dict):
        return None
    values = {}
    for source, field in (("input_tokens", "input"), ("cache_read_input_tokens", "cache_read"),
                          ("cache_creation_input_tokens", "cache_write"), ("output_tokens", "output")):
        value = usage.get(source, 0)
        if type(value) is not int or value < 0:
            diagnostics["invalid_usage_rows"] += 1
            return None
        values[field] = value
    details = usage.get("output_tokens_details")
    thinking = details.get("thinking_tokens") if isinstance(details, dict) else None
    values["reasoning"] = thinking if type(thinking) is int and thinking >= 0 else None
    return values


def typed_prompt(row):
    """Older transcripts without origin markers: typed text that is not a wrapper or interruption."""
    if row.get("isSidechain") or row.get("isMeta"):
        return False
    content = (row.get("message") or {}).get("content") if isinstance(row.get("message"), dict) else None
    if isinstance(content, list):
        parts = [part for part in content if isinstance(part, dict)]
        if any(part.get("type") == "tool_result" for part in parts):
            return False
        content = " ".join(part.get("text", "") for part in parts if part.get("type") == "text")
    if not isinstance(content, str) or not content.strip():
        return False
    return not WRAPPERS.match(content) and not content.startswith("[Request interrupted")


def session_identity(row, subagent_file):
    agent = row.get("agentId")
    if subagent_file or row.get("isSidechain") or agent:
        return digest("claude", "subagent", row["sessionId"], agent or ""), "subagent"
    return digest("claude", "session", row["sessionId"]), "main"


def lineage(rows):
    """(child, parent) session digests from Claude's derived-from rows (fork, clear, compact)."""
    pairs = set()
    for row in rows:
        if row.get("type") != "derived-from" or not isinstance(row.get("sessionId"), str):
            continue
        for source in row.get("sessions") or []:
            parent = source.get("id") if isinstance(source, dict) else None
            if isinstance(parent, str) and parent != row["sessionId"]:
                pairs.add((digest("claude", "session", row["sessionId"]), digest("claude", "session", parent)))
    return pairs


# ============================================================
# One transcript
# ============================================================

def read_rows(path, diagnostics):
    lines, incomplete = split_lines(Path(path).read_bytes())
    diagnostics["incomplete_tail_lines"] += incomplete
    rows = []
    for raw in lines:
        try:
            row = json.loads(raw)
        except ValueError:
            diagnostics["malformed_lines"] += 1
            continue
        if isinstance(row, dict):
            rows.append(row)
        else:
            diagnostics["malformed_lines"] += 1
    return rows


def parse(path, rows, depths):
    """Parsed file: {state, session_key, events, diagnostics}. depths maps main-session digests to lineage depth."""
    diagnostics = Counter()
    subagent_file = "subagents" in Path(path).parts
    has_origin = any(row.get("type") == "user" and "origin" in row for row in rows)
    starts, main_key = {}, ""
    for row in rows:
        stamp = parse_time(row.get("timestamp"))
        if stamp and isinstance(row.get("sessionId"), str):
            key, _ = session_identity(row, subagent_file)
            starts[key] = min(starts.get(key, stamp), stamp)
            main_key = main_key or digest("claude", "session", row["sessionId"])
    responses, result = {}, []
    for line, row in enumerate(rows):
        kind = row.get("type")
        if kind not in ("user", "assistant") or not isinstance(row.get("sessionId"), str):
            continue
        stamp, entrypoint = parse_time(row.get("timestamp")), row.get("entrypoint")
        if stamp is None:
            diagnostics["rows_without_timestamp"] += 1
            continue
        if entrypoint not in LOCAL_ENTRYPOINTS:
            diagnostics["excluded_rows"] += 1
            continue
        session_key, session_kind = session_identity(row, subagent_file)
        depth = depths.get(digest("claude", "session", row["sessionId"]), 0)
        # Forks copy rows with their original timestamps; on equal times the ancestor session owns them.
        order = f"{depth:03d}|{rank_time(starts.get(session_key))}|{session_key}|{line:09d}"
        base = {"session_key": session_key, "session_kind": session_kind, "client": entrypoint, "stamp": stamp, "order": order}
        if kind == "assistant":
            merge_response(responses, row, base, diagnostics)
        elif session_kind == "main":
            origin = row.get("origin") if isinstance(row.get("origin"), dict) else {}
            human = origin.get("kind") == "human" if has_origin else typed_prompt(row)
            if human and isinstance(row.get("uuid"), str):
                result.append(event("prompt", digest("claude", "uuid", row["uuid"]), base, {}, None, None, int(not has_origin)))
    for request, group in responses.items():
        result.append(event("response", digest("claude", "request", request), group, group["tokens"],
                            group["model"], group["effort"], 0))
    return {"state": "imported", "reason": "", "session_key": main_key, "events": result, "diagnostics": diagnostics}


def merge_response(responses, row, base, diagnostics):
    message = row.get("message") if isinstance(row.get("message"), dict) else {}
    request = row.get("requestId")
    if message.get("model") == SYNTHETIC_MODEL:
        diagnostics["synthetic_error_rows"] += 1
        return
    if not isinstance(request, str):
        diagnostics["assistant_rows_without_request"] += 1
        return
    values = tokens(message.get("usage"), diagnostics)
    if values is None:
        return
    group = responses.get(request)
    # Rows of one response repeat its usage; keep the earliest time and the largest (final) output.
    if group is None:
        responses[request] = {**base, "tokens": values, "model": message.get("model") or "unknown", "effort": row.get("effort")}
        return
    diagnostics["response_block_rows_merged"] += 1
    if values["output"] > group["tokens"]["output"]:
        group.update(tokens=values, model=message.get("model") or "unknown", effort=row.get("effort"),
                     session_key=base["session_key"], session_kind=base["session_kind"], client=base["client"])
    if base["stamp"] < group["stamp"]:
        group["stamp"] = base["stamp"]


def event(kind, key, base, values, model, effort, derived):
    ts_ms, day, hour = time_fields(base["stamp"])
    return {"provider": "claude", "kind": kind, "key": key, "session_key": base["session_key"],
            "session_kind": base["session_kind"], "scope": "", "rank": f"{rank_time(base['stamp'])}|{base['order']}", "ts_ms": ts_ms, "day": day, "hour": hour,
            "model": model, "client": base["client"], "effort": effort,
            "input": values.get("input"), "cache_read": values.get("cache_read"), "cache_write": values.get("cache_write"),
            "output": values.get("output"), "reasoning": values.get("reasoning"), "derived": derived}
