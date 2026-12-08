"""Claude Code reference rules: project transcripts to keyed sessions, prompts and responses.

Why: an independent, whole-file implementation of the documented counting rules,
used to validate the production importer against real local history. Depends on
common.py and transcripts under <config>/projects (main and subagents/ files).
Only allow-listed fields are read; message text is inspected solely to recognise
command wrappers in transcripts that predate the explicit origin marker.
"""

import json
import re
from pathlib import Path

from .common import parse_time, split_lines

LOCAL_ENTRYPOINTS = {"cli", "claude-vscode", "claude-desktop", "sdk-ts", "sdk-py", "sdk-cli"}
WRAPPERS = re.compile(r"^\s*<(command-name|command-message|command-args|local-command-[a-z]+|bash-input|"
                      r"bash-stdout|bash-stderr|system-reminder|task-notification)\b")
SYNTHETIC_MODEL = "<synthetic>"


# ============================================================
# Discovery
# ============================================================

def transcript_files(config_dir):
    return sorted(Path(config_dir).glob("projects/**/*.jsonl"))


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


def message_text(content):
    if isinstance(content, str):
        return content, False
    if not isinstance(content, list):
        return "", False
    parts = [part for part in content if isinstance(part, dict)]
    if any(part.get("type") == "tool_result" for part in parts):
        return "", True
    return " ".join(part.get("text", "") for part in parts if part.get("type") == "text"), False


def heuristic_prompt(row):
    """Older transcripts without origin markers: typed text that is not a wrapper or interruption."""
    if row.get("isSidechain") or row.get("isMeta"):
        return False
    text, tool_result = message_text((row.get("message") or {}).get("content"))
    return not tool_result and bool(text.strip()) and not WRAPPERS.match(text) and not text.startswith("[Request interrupted")


# ============================================================
# One transcript
# ============================================================

def lineage_depths(paths):
    """Depth of each session in Claude's derived-from graph; forks copy rows with the original timestamps."""
    parents = {}
    for path in paths:
        try:
            data = Path(path).read_bytes()
        except OSError:
            continue
        for raw in data.split(b"\n"):
            if b'"derived-from"' not in raw:
                continue
            try:
                row = json.loads(raw)
            except ValueError:
                continue
            child = row.get("sessionId")
            for source in row.get("sessions") or []:
                parent = source.get("id") if isinstance(source, dict) else None
                if isinstance(child, str) and isinstance(parent, str) and parent != child:
                    parents.setdefault(child, set()).add(parent)

    def depth(session, seen=()):
        if session in seen:
            return 0
        return 1 + max((depth(parent, seen + (session,)) for parent in parents.get(session, ())), default=-1)
    return {session: depth(session) for session in parents}


def read_transcript(path, file_index, tally, extra, depths):
    diagnostics = tally.diagnostics
    try:
        lines, incomplete_tail = split_lines(Path(path).read_bytes())
    except OSError:
        diagnostics["unreadable_files"] += 1
        return
    diagnostics["incomplete_tail_lines"] += incomplete_tail
    subagent_file = "subagents" in Path(path).parts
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
    has_origin = any(row.get("type") == "user" and "origin" in row for row in rows)
    starts = {}
    for row in rows:
        stamp = parse_time(row.get("timestamp"))
        if stamp and isinstance(row.get("sessionId"), str):
            key = session_key(row, subagent_file)
            starts[key] = min(starts.get(key, stamp), stamp)
    responses = {}
    for line, row in enumerate(rows):
        kind = row.get("type")
        if kind == "cost-state" and isinstance(row.get("modelUsage"), dict):
            extra.setdefault("cost_state", {})[row.get("sessionId")] = row["modelUsage"]
        if kind not in ("user", "assistant") or not isinstance(row.get("sessionId"), str):
            continue
        stamp = parse_time(row.get("timestamp"))
        entrypoint = row.get("entrypoint")
        if stamp is None:
            diagnostics["rows_without_timestamp"] += 1
            continue
        if entrypoint not in LOCAL_ENTRYPOINTS:
            diagnostics[f"excluded_rows:entrypoint={entrypoint}"] += 1
            continue
        key = session_key(row, subagent_file)
        main = key[0] == "main"
        tally.session(key, "main" if main else "subagent", entrypoint, starts.get(key))
        # On equal timestamps the ancestor session owns a copied row.
        order = (depths.get(row["sessionId"], 0), starts[key].isoformat(), file_index, line)
        if kind == "assistant":
            message = row.get("message") if isinstance(row.get("message"), dict) else {}
            request = row.get("requestId")
            if message.get("model") == SYNTHETIC_MODEL:
                diagnostics["synthetic_error_rows"] += 1
                continue
            if not isinstance(request, str):
                diagnostics["assistant_rows_without_request"] += 1
                continue
            values = tokens(message.get("usage"), diagnostics)
            if values is None:
                continue
            group = responses.get(request)
            if group:
                diagnostics["response_block_rows_merged"] += 1
            # Rows of one response repeat its usage; keep the earliest time and the largest (final) output.
            if not group or values["output"] > group["tokens"]["output"]:
                responses[request] = {"stamp": min(stamp, group["stamp"]) if group else stamp, "tokens": values,
                                      "session": key, "model": message.get("model"), "order": group["order"] if group else order,
                                      "client": entrypoint, "effort": row.get("effort")}
            else:
                group["stamp"] = min(stamp, group["stamp"])
        elif kind == "user" and main:
            origin = row.get("origin") if isinstance(row.get("origin"), dict) else {}
            if has_origin and origin.get("kind") == "human" and isinstance(row.get("uuid"), str):
                tally.prompt(("claude", "uuid", row["uuid"]), stamp, key, False, order)
            elif not has_origin and heuristic_prompt(row) and isinstance(row.get("uuid"), str):
                tally.prompt(("claude", "uuid", row["uuid"]), stamp, key, True, order)
    for request, group in responses.items():
        tally.response(("claude", request), group["stamp"], group["session"], group["model"], group["tokens"], False,
                       group["order"], client=group["client"], effort=group["effort"])


def session_key(row, subagent_file):
    agent = row.get("agentId")
    if subagent_file or row.get("isSidechain") or agent:
        return ("subagent", row["sessionId"], agent or "")
    return ("main", row["sessionId"])


def count(config_dirs, tally):
    extra = {}
    paths = [path for config_dir in config_dirs for path in transcript_files(config_dir)]
    depths = lineage_depths(paths)
    for path in paths:
        tally.diagnostics["files"] += 1
        tally.diagnostics["subagent_files"] += "subagents" in path.parts
        read_transcript(path, tally.diagnostics["files"], tally, extra, depths)
    return extra
