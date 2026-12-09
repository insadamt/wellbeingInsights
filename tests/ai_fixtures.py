"""Synthetic Codex and Claude Code homes for AI Activity tests.

Why: every counting rule and edge case observed in real local logs is reproduced
here with invented IDs, text and numbers, so tests never read or modify real
agent data. Depends on the standard library; .zst copies need compression.zstd
or the zstd command (callers skip those cases otherwise).
Expected values for these fixtures are written out by hand in test_ai_reference.py.
"""

import json
from pathlib import Path
import shutil
import sqlite3
import subprocess

try:
    from compression import zstd as _zstd
except ImportError:  # Python < 3.14
    _zstd = None

CANARY = "CANARY-PRIVATE-TEXT"
SESSION = {name: f"{index:08x}-0000-4000-8000-{index:012x}" for index, name in enumerate("ABCDEFGH", start=10)}
CLAUDE = {name: f"{index:08x}-1111-4000-8000-{index:012x}" for index, name in enumerate(["S1", "S2", "S3", "S4"], start=1)}


def zstd_available():
    return _zstd is not None or shutil.which("zstd") is not None


def compress(data):
    if _zstd is not None:
        return _zstd.compress(data)
    return subprocess.run(["zstd", "-q", "-c"], input=data, capture_output=True, check=True).stdout


def write_lines(path, records, tail=b""):
    path.parent.mkdir(parents=True, exist_ok=True)
    data = b"".join((record if isinstance(record, bytes) else json.dumps(record).encode()) + b"\n" for record in records)
    path.write_bytes(data + tail)
    return data + tail


# ============================================================
# Codex records
# ============================================================

def env(stamp, kind, payload):
    return {"timestamp": stamp, "type": kind, "payload": payload}


def usage(input_tokens, cached, output, reasoning=0):
    return {"input_tokens": input_tokens, "cached_input_tokens": cached, "cache_write_input_tokens": 0,
            "output_tokens": output, "reasoning_output_tokens": reasoning, "total_tokens": input_tokens + output}


def meta(session, stamp, originator="Codex Desktop", source="vscode", thread_source="user", **extra):
    return env(stamp, "session_meta", {"id": session, "timestamp": stamp, "originator": originator, "source": source,
                                       "thread_source": thread_source, "cwd": f"/home/u/{CANARY}", **extra})


def context(stamp, turn, model="gpt-test", effort="medium"):
    return env(stamp, "turn_context", {"turn_id": turn, "model": model, "effort": effort, "cwd": f"/home/u/{CANARY}"})


def record(stamp, session, turn, response, values, thread_total):
    thread = dict(values, total_tokens=thread_total)
    return env(stamp, "token_usage_record", {"session_id": session, "thread_id": session, "turn_id": turn,
                                             "response_id": response, "usage": values, "thread_token_usage": thread})


def counter(stamp, total, last):
    return env(stamp, "event_msg", {"type": "token_count", "info": {"total_token_usage": total, "last_token_usage": last},
                                    "rate_limits": {"plan_type": "plus"}})


def prompt_item(stamp, turn, item, text):
    return env(stamp, "event_msg", {"type": "item_completed", "turn_id": turn,
                                    "item": {"type": "UserMessage", "id": item, "content": [{"type": "text", "text": text}]}})


def user_message(stamp, text):
    return env(stamp, "response_item", {"type": "message", "role": "user", "content": [{"type": "input_text", "text": text}]})


def build_codex(home):
    """Codex home with direct, derived, inherited, excluded and duplicated sessions."""
    codex = Path(home) / ".codex"
    a, b, c, d, e, f, g = (SESSION[name] for name in "ABCDEFG")
    session_a = [
        meta(a, "2026-12-01T10:00:00Z"),
        context("2026-12-01T10:00:01Z", "tA1"),
        prompt_item("2026-12-01T10:00:01Z", "tA1", "uA1", f"{CANARY} prompt one"),
        counter("2026-12-01T10:00:04Z", usage(1000, 600, 200, 50), usage(1000, 600, 200, 50)),
        record("2026-12-01T10:00:04Z", a, "tA1", "rA1", usage(1000, 600, 200, 50), 1200),
        record("2026-12-01T10:00:09Z", a, "tA1", "rA2", usage(500, 400, 100), 1800),
        {"timestamp": "2026-12-01T10:00:10Z", "type": "future_record", "payload": {}},
        context("2026-12-01T11:00:00Z", "tA2", model="gpt-other", effort="high"),
        prompt_item("2026-12-01T11:00:00Z", "tA2", "uA2", "second"),
        prompt_item("2026-12-01T11:00:30Z", "tA2", "uA3", "steering while busy"),
        record("2026-12-01T11:00:40Z", a, "tA2", "rA3", usage(300, 0, 30, 10), 2130),
    ]
    data = write_lines(codex / "sessions/2026/12/01" / f"rollout-2026-12-01T10-00-00-{a}.jsonl", session_a)
    # The same session again as a compressed active copy and an archived copy.
    if zstd_available():
        zst = codex / "sessions/2026/12/01" / f"rollout-2026-12-01T10-00-00-{a}.jsonl.zst"
        zst.write_bytes(compress(data))
    write_lines(codex / "archived_sessions" / f"rollout-2026-12-01T10-00-00-{a}.jsonl", session_a)

    write_lines(codex / "sessions/2026/12/02" / f"rollout-2026-12-02T09-00-00-{b}.jsonl", [
        meta(b, "2026-12-02T09:00:00Z", originator="codex_vscode"),
        context("2026-12-02T09:00:01Z", "tB1"),
        user_message("2026-12-02T09:00:01Z", "<environment_context>cwd</environment_context>"),
        user_message("2026-12-02T09:00:01Z", "# AGENTS.md instructions for /home/u"),
        user_message("2026-12-02T09:00:02Z", f"{CANARY} real question"),
        counter("2026-12-02T09:00:05Z", usage(80, 20, 20), usage(80, 20, 20)),
        counter("2026-12-02T09:00:06Z", usage(80, 20, 20), usage(80, 20, 20)),
        counter("2026-12-02T09:00:09Z", usage(200, 50, 50, 10), usage(120, 30, 30, 10)),
        b"{not json",
        context("2026-12-02T09:30:00Z", "tB2"),
        user_message("2026-12-02T09:30:00Z", "follow-up question"),
        counter("2026-12-02T09:30:05Z", usage(30, 0, 10), usage(30, 0, 10)),
        counter("2026-12-02T09:30:09Z", usage(70, 10, 20), usage(40, 10, 10)),
    ], tail=b'{"timestamp": "2026-12-02T09:31:00Z", "type": "event_')

    write_lines(codex / "sessions/2026/12/01" / f"rollout-2026-12-01T10-05-00-{c}.jsonl", [
        meta(c, "2026-12-01T10:05:00Z", source={"subagent": {"thread_spawn": {"parent_thread_id": a}}},
             thread_source="subagent", forked_from_id=a),
        meta(a, "2026-12-01T10:00:00Z"),
        context("2026-12-01T10:00:01Z", "tA1"),
        prompt_item("2026-12-01T10:00:01Z", "tA1", "uA1", f"{CANARY} prompt one"),
        counter("2026-12-01T10:00:04Z", usage(1000, 600, 200, 50), usage(1000, 600, 200, 50)),
        context("2026-12-01T10:05:01Z", "tC1"),
        record("2026-12-01T10:05:05Z", c, "tC1", "rC1", usage(50, 0, 5), 55),
    ])
    write_lines(codex / "sessions/2026/12/01" / f"rollout-2026-12-01T10-06-00-{d}.jsonl", [
        meta(d, "2026-12-01T10:06:00Z", source={"subagent": {"other": "guardian"}}, thread_source="guardian_review"),
        context("2026-12-01T10:06:01Z", "tD1", model="codex-auto-review", effort="low"),
        record("2026-12-01T10:06:05Z", d, "tD1", "rD1", usage(100, 50, 10), 5110),
    ])
    for session, originator in ((e, "codex_cloud_runner"), (f, "Codex Desktop")):
        write_lines(codex / "sessions/2026/12/01" / f"rollout-2026-12-01T12-00-00-{session}.jsonl", [
            meta(session, "2026-12-01T12:00:00Z", originator=originator),
            context("2026-12-01T12:00:01Z", f"t{session}"),
            prompt_item("2026-12-01T12:00:01Z", f"t{session}", "u1", "excluded"),
            record("2026-12-01T12:00:05Z", session, f"t{session}", f"r{session}", usage(9, 0, 9), 18),
        ])
    write_lines(codex / "sessions/2026/12/03" / f"rollout-2026-12-03T12-00-00-{g}.jsonl", [
        meta(g, "2026-12-03T12:00:00Z", originator="codex-tui", source="cli"),
        context("2026-12-03T12:00:01Z", "tG1"),
        prompt_item("2026-12-03T12:00:01Z", "tG1", "item-1", "day one"),
        record("2026-12-03T12:00:05Z", g, "tG1", "rG1", usage(10, 0, 1), 11),
        context("2026-12-04T12:00:01Z", "tG2"),
        prompt_item("2026-12-04T12:00:01Z", "tG2", "item-2", "day two"),
        record("2026-12-04T12:00:05Z", g, "tG2", "rG2", usage(10, 0, 1), 22),
    ])
    write_lines(codex / "sessions/2026/12/05" / "rollout-2026-12-05T00-00-00-orphan.jsonl",
                [context("2026-12-05T00:00:01Z", "tOrphan")])
    return codex


def build_catalog(codex):
    """Desktop catalog in WAL mode listing session F under a remote host; returns an open writer."""
    path = codex / "sqlite" / "codex.db"
    path.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(path)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("CREATE TABLE local_thread_catalog(host_id TEXT, thread_id TEXT)")
    db.executemany("INSERT INTO local_thread_catalog VALUES (?, ?)",
                   [("local", SESSION["A"]), ("chatgpt:workspace", SESSION["F"])])
    db.commit()
    db.close()
    writer = sqlite3.connect(path, isolation_level=None)
    writer.execute("BEGIN IMMEDIATE")
    writer.execute("INSERT INTO local_thread_catalog VALUES ('chatgpt:workspace', ?)", (SESSION["G"],))
    return writer


# ============================================================
# Claude Code transcripts
# ============================================================

def row(kind, session, stamp, uuid, entrypoint="cli", **extra):
    return {"type": kind, "sessionId": session, "timestamp": stamp, "uuid": uuid, "entrypoint": entrypoint,
            "cwd": f"/home/u/{CANARY}", "version": "2.1.0", **extra}


def human(session, stamp, uuid, prompt, text, origin=True, **extra):
    fields = {"promptId": prompt, "message": {"role": "user", "content": text}, **extra}
    if origin:
        fields["origin"] = {"kind": "human"}
    return row("user", session, stamp, uuid, **fields)


def reply(session, stamp, uuid, request, usage_fields, model="claude-sonnet-4-6", **extra):
    return row("assistant", session, stamp, uuid, requestId=request, effort="high",
               message={"id": "msg_" + request, "model": model, "role": "assistant",
                        "content": [{"type": "text", "text": f"{CANARY} answer"}], "usage": usage_fields}, **extra)


def claude_usage(input_tokens, cache_read, cache_write, output, thinking=None):
    fields = {"input_tokens": input_tokens, "cache_read_input_tokens": cache_read,
              "cache_creation_input_tokens": cache_write, "output_tokens": output}
    if thinking is not None:
        fields["output_tokens_details"] = {"thinking_tokens": thinking}
    return fields


def build_claude(home):
    """Claude config with split responses, a fork copy, a subagent, a remote session and an older format."""
    projects = Path(home) / ".claude" / "projects" / "-home-u-proj"
    s1, s2, s3, s4 = (CLAUDE[name] for name in ("S1", "S2", "S3", "S4"))
    first_prompt = human(s1, "2026-12-01T09:00:00Z", "u1", "p1", f"{CANARY} claude prompt")
    first_reply = [
        reply(s1, "2026-12-01T09:00:05Z", "a1", "req_1", claude_usage(3, 100, 50, 5)),
        reply(s1, "2026-12-01T09:00:06Z", "a2", "req_1", claude_usage(3, 100, 50, 40, thinking=12)),
        reply(s1, "2026-12-01T09:00:07Z", "a3", "req_1", claude_usage(3, 100, 50, 40, thinking=12)),
    ]
    write_lines(projects / f"{s1}.jsonl", [
        first_prompt, *first_reply,
        row("user", s1, "2026-12-01T09:00:08Z", "t1", message={"content": [{"type": "tool_result", "content": CANARY}]}),
        row("user", s1, "2026-12-01T09:00:09Z", "i1", message={"content": [{"type": "text", "text": "[Request interrupted by user]"}]}),
        row("user", s1, "2026-12-01T09:00:10Z", "c1", isMeta=True, message={"content": "<command-name>/effort</command-name>"}),
        row("assistant", s1, "2026-12-01T09:00:11Z", "x1", message={"model": "<synthetic>", "usage": claude_usage(0, 0, 0, 0)}),
        human(s1, "2026-12-01T10:00:00Z", "u2", "p2", "second prompt"),
        reply(s1, "2026-12-01T10:00:05Z", "a4", "req_2", claude_usage(2, 200, 0, 10)),
        {"type": "cost-state", "sessionId": s1, "modelUsage": {"claude-sonnet-4-6": {"inputTokens": 5, "outputTokens": 50}}},
    ])
    write_lines(projects / s1 / "subagents" / "agent-a1.jsonl", [
        row("user", s1, "2026-12-01T09:30:00Z", "su1", isSidechain=True, agentId="a1", message={"content": "task"}),
        reply(s1, "2026-12-01T09:30:05Z", "sa1", "req_3", claude_usage(1, 10, 5, 3), isSidechain=True, agentId="a1"),
    ])
    copied_prompt = dict(first_prompt, sessionId=s2, promptId="p9")
    write_lines(projects / f"{s2}.jsonl", [
        {"type": "derived-from", "v": 1, "sessionId": s2, "sessions": [{"type": "claude_code_session", "id": s1, "via": "fork"}]},
        copied_prompt, *[dict(item, sessionId=s2) for item in first_reply],
        human(s2, "2026-12-02T08:00:00Z", "u3", "p3", "fork prompt"),
        reply(s2, "2026-12-02T08:00:05Z", "a5", "req_4", claude_usage(4, 0, 20, 6)),
    ])
    write_lines(projects / f"{s3}.jsonl", [
        human(s3, "2026-12-01T13:00:00Z", "u4", "p4", "remote", entrypoint="remote-sandbox"),
        reply(s3, "2026-12-01T13:00:05Z", "a6", "req_5", claude_usage(1, 1, 1, 1), entrypoint="remote-sandbox"),
    ])
    write_lines(projects / f"{s4}.jsonl", [
        row("user", s4, "2026-11-29T12:00:00Z", "o1", message={"content": f"{CANARY} old prompt"}),
        row("user", s4, "2026-11-29T12:00:01Z", "o2", message={"content": "<command-name>/model</command-name>"}),
        row("user", s4, "2026-11-29T12:00:02Z", "o3", message={"content": [{"type": "text", "text": "[Request interrupted by user]"}]}),
        b"{broken",
        reply(s4, "2026-11-29T12:00:05Z", "a7", "req_6", {"input_tokens": 7, "output_tokens": 7}),
        row("user", s4, "2026-11-29T12:00:06Z", "o4", message={"content": [{"type": "tool_result", "content": "x"}]}),
    ])
    return Path(home) / ".claude"
