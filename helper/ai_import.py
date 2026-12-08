"""Incremental, restart-safe AI Activity importer and its low-priority companion entry point.

Why: reads local Codex rollouts and Claude Code transcripts (read-only) and
stores keyed usage in the archive. Each changed file is parsed outside any
transaction, then its events replace that file's previous events and the
affected keys are re-resolved, all in one short transaction. Killing the
process at any point leaves either the old or the new state of a file, never a
partial one. Files that disappear keep their events, so history outlives the
agents' own logs. Depends on ai_codex.py, ai_claude.py, ai_sources.py and the
archive store.

Usage (companion): python3 ai_import.py [--home DIR]
"""

import argparse
from collections import Counter
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import sys
import time

import ai_claude
import ai_codex
from ai_schema import EVENT_COLUMNS, OWNER_WIDTH, RULES_VERSION
from ai_sources import (claude_dirs, claude_files, codex_files, codex_homes, compression_supported, connect_read_only,
                        digest, file_identity)
from store import archive_path, connect, metadata, set_metadata

BATCH_SECONDS = 1.5
BATCH_FILES = 64


# ============================================================
# Stored state
# ============================================================

def stored_files(db):
    return {row["file_key"]: row for row in db.execute("SELECT file_key,size,mtime_ns,inode,rules,state FROM ai_files")}


def unchanged(row, identity, supported):
    if row is None or row["rules"] != RULES_VERSION or (row["size"], row["mtime_ns"], row["inode"]) != identity:
        return False
    return row["state"] != "unsupported" or not supported


def generation(db):
    return metadata(db).get("ai_generation", "0")


def remote_sessions(homes, diagnostics):
    """Session digests the Codex Desktop catalog lists under a non-local host."""
    remote = set()
    for home in homes:
        path = Path(home) / "sqlite" / "codex.db"
        if not path.exists():
            continue
        try:
            catalog = connect_read_only(path)
            try:
                rows = catalog.execute("SELECT thread_id FROM local_thread_catalog WHERE host_id != 'local'").fetchall()
            finally:
                catalog.close()
        except Exception:
            diagnostics["remote_catalog_unreadable"] += 1
            continue
        remote |= {digest("codex", "session", row[0]) for row in rows if isinstance(row[0], str)}
    return remote


# ============================================================
# Writing one file and resolving its keys
# ============================================================

def write_file(db, file_key, provider, identity, parsed, floor_ms):
    """Replace one file's events and re-resolve every key it had or has. Caller owns the transaction."""
    touched = {(row[0], row[1], row[2]) for row in
               db.execute("SELECT provider,kind,key FROM ai_events WHERE file_key=?", (file_key,))}
    turns = {row[0] for row in db.execute("SELECT turn FROM ai_turns WHERE file_key=?", (file_key,))}
    db.execute("DELETE FROM ai_events WHERE file_key=?", (file_key,))
    db.execute("DELETE FROM ai_turns WHERE file_key=?", (file_key,))
    db.executemany("INSERT INTO ai_turns VALUES (?,?,?)",
                   [(turn, file_key, parsed["owner"]) for turn in sorted(parsed.get("turns", ()))])
    turns |= set(parsed.get("turns", ()))
    columns = ",".join(EVENT_COLUMNS)
    rows = [tuple(file_key if column == "file_key" else event[column] for column in EVENT_COLUMNS)
            for event in parsed["events"] if event["ts_ms"] >= floor_ms]
    # Within one file the earliest line wins a repeated key.
    db.executemany(f"INSERT OR IGNORE INTO ai_events({columns}) VALUES ({','.join('?' * len(EVENT_COLUMNS))})",
                   sorted(rows, key=lambda row: row[EVENT_COLUMNS.index("rank")]))
    touched |= {(row[0], row[1], row[2]) for row in rows}
    # A changed turn owner can make copies in other files eligible or ineligible.
    for turn in turns:
        touched |= {(row[0], row[1], row[2]) for row in
                    db.execute("SELECT provider,kind,key FROM ai_events WHERE scope=?", (turn,))}
    diagnostics = dict(parsed["diagnostics"], reason=parsed["reason"]) if parsed["reason"] else dict(parsed["diagnostics"])
    db.execute("INSERT OR REPLACE INTO ai_files VALUES (?,?,?,?,?,?,?,?,?,?)",
               (file_key, provider, *identity, RULES_VERSION, parsed["session_key"], parsed["state"],
                json.dumps(diagnostics, sort_keys=True), int(time.time() * 1000)))
    resolve(db, touched)
    return len(rows)


def resolve(db, keys):
    """Each key's counted record is its lowest-ranked eligible copy. A Codex copy is eligible only
    in the session that owns its turn. A key no file still holds disappears only when its recorded
    file was re-read, so restored history and history whose logs were deleted stay."""
    if not keys:
        return
    db.execute("CREATE TEMP TABLE IF NOT EXISTS ai_touched(provider TEXT, kind TEXT, key TEXT, PRIMARY KEY(provider,kind,key)) WITHOUT ROWID")
    db.execute("CREATE TEMP TABLE IF NOT EXISTS ai_pick(provider TEXT, kind TEXT, key TEXT, pick TEXT, PRIMARY KEY(provider,kind,key)) WITHOUT ROWID")
    db.execute("DELETE FROM ai_touched")
    db.execute("DELETE FROM ai_pick")
    db.executemany("INSERT OR IGNORE INTO ai_touched VALUES (?,?,?)", keys)
    # Restored records have no parse state; they keep competing so a surviving copy cannot displace them.
    db.execute(f"""INSERT INTO ai_pick
                   SELECT provider,kind,key,MIN(pick) FROM (
                     SELECT e.provider,e.kind,e.key,e.rank || '|' || e.file_key AS pick FROM ai_touched t CROSS JOIN ai_events e
                     WHERE e.provider=t.provider AND e.kind=t.kind AND e.key=t.key AND (e.scope='' OR substr(e.rank,1,{OWNER_WIDTH}) = COALESCE(
                       (SELECT MIN(owner) FROM ai_turns WHERE turn=e.scope), substr(e.rank,1,{OWNER_WIDTH})))
                     UNION ALL
                     SELECT r.provider,r.kind,r.key,r.rank || '|' || r.file_key FROM ai_touched t CROSS JOIN ai_records r
                     WHERE r.provider=t.provider AND r.kind=t.kind AND r.key=t.key
                       AND r.file_key NOT IN (SELECT file_key FROM ai_files))
                   GROUP BY provider,kind,key""")
    columns = ",".join(f"e.{column}" for column in EVENT_COLUMNS)
    db.execute(f"""INSERT OR REPLACE INTO ai_records({",".join(EVENT_COLUMNS)})
                   SELECT {columns} FROM ai_pick p CROSS JOIN ai_events e
                     WHERE e.provider=p.provider AND e.kind=p.kind AND e.key=p.key AND e.rank || '|' || e.file_key=p.pick""")
    db.execute("""DELETE FROM ai_records WHERE (provider,kind,key) IN (SELECT provider,kind,key FROM ai_touched)
                  AND (provider,kind,key) NOT IN (SELECT provider,kind,key FROM ai_pick)
                  AND file_key IN (SELECT file_key FROM ai_files)""")


def write_lineage(db, pairs):
    db.executemany("INSERT OR IGNORE INTO ai_lineage VALUES (?,?)", sorted(pairs))


def lineage_depths(db):
    parents = {}
    for child, parent in db.execute("SELECT child,parent FROM ai_lineage"):
        parents.setdefault(child, set()).add(parent)

    def depth(session, seen):
        if session in seen:
            return 0
        return 1 + max((depth(parent, seen | {session}) for parent in parents.get(session, ())), default=-1)
    return {session: depth(session, frozenset()) for session in parents}


# ============================================================
# Import run
# ============================================================

class Run:
    """One pass over every source. Writes are batched into short transactions."""

    def __init__(self, db, home):
        self.db, self.home = db, Path(home)
        self.generation = generation(db)
        self.floor_ms = int(metadata(db).get("ai_floor_ms", "0"))
        self.known = stored_files(db)
        self.supported = compression_supported()
        self.diagnostics = Counter()
        self.pending, self.pending_since = [], time.monotonic()
        self.changed_files = self.events = 0
        self.aborted = False

    def queue(self, path, provider, parsed_factory):
        if self.aborted:
            return
        file_key = digest("file", str(path))
        try:
            identity = file_identity(path)
        except OSError:
            self.diagnostics["unreadable_files"] += 1
            return
        if unchanged(self.known.get(file_key), identity, self.supported):
            return
        try:
            parsed = parsed_factory()
        except OSError:
            self.diagnostics["unreadable_files"] += 1
            return
        self.pending.append((file_key, provider, identity, parsed))
        if len(self.pending) >= BATCH_FILES or time.monotonic() - self.pending_since >= BATCH_SECONDS:
            self.flush()

    def flush(self, extra=None):
        if not self.pending and not extra:
            return
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            # Clear or restore bumps the generation; stop instead of writing stale results over it.
            if generation(self.db) != self.generation:
                self.aborted = True
                self.pending = []
                return
            if extra:
                extra()
            for file_key, provider, identity, parsed in self.pending:
                self.events += write_file(self.db, file_key, provider, identity, parsed, self.floor_ms)
                self.changed_files += 1
        self.pending, self.pending_since = [], time.monotonic()

    def codex(self):
        homes = codex_homes(self.home)
        remote = remote_sessions(homes, self.diagnostics)
        self.exclude_remote(remote)
        for home in homes:
            for path in codex_files(home):
                self.queue(path, "codex", lambda path=path: ai_codex.parse(path, remote))
        self.flush()

    def exclude_remote(self, remote):
        """Sessions the catalog later lists under a remote host lose their imported events."""
        rows = [row for row in self.db.execute("SELECT file_key,size,mtime_ns,inode,session_key FROM ai_files "
                                               "WHERE provider='codex' AND state='imported'") if row["session_key"] in remote]
        for row in rows:
            owners = self.db.execute("SELECT turn,owner FROM ai_turns WHERE file_key=?", (row["file_key"],)).fetchall()
            parsed = {"state": "excluded", "reason": "remote_host", "session_key": row["session_key"], "events": [],
                      "turns": {turn for turn, _ in owners}, "owner": owners[0][1] if owners else "",
                      "diagnostics": Counter()}
            self.pending.append((row["file_key"], "codex", (row["size"], row["mtime_ns"], row["inode"]), parsed))
        self.flush()

    def claude(self):
        changed = []
        for config_dir in claude_dirs(self.home):
            for path in claude_files(config_dir):
                file_key = digest("file", str(path))
                try:
                    identity = file_identity(path)
                except OSError:
                    self.diagnostics["unreadable_files"] += 1
                    continue
                if not unchanged(self.known.get(file_key), identity, self.supported):
                    changed.append(path)
        # Lineage first: a fork's copied rows tie with the original on time and the ancestor must win.
        pairs = set()
        for path in changed:
            try:
                rows = ai_claude.read_rows(path, Counter())
            except OSError:
                continue
            pairs |= ai_claude.lineage(rows)
        if pairs:
            self.flush(extra=lambda: write_lineage(self.db, pairs))
        depths = lineage_depths(self.db)
        for path in changed:
            def parsed(path=path):
                diagnostics = Counter()
                result = ai_claude.parse(path, ai_claude.read_rows(path, diagnostics), depths)
                result["diagnostics"].update(diagnostics)
                return result
            self.queue(path, "claude", parsed)
        self.flush()

    def finish(self):
        if self.aborted:
            return
        stamp = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
        with self.db:
            if generation(self.db) == self.generation:
                set_metadata(self.db, "ai_last_import", stamp)
                set_metadata(self.db, "ai_run_diagnostics", json.dumps(dict(self.diagnostics), sort_keys=True))


def run(db, home):
    """Import everything new or changed. Returns counts only."""
    job = Run(db, home)
    job.codex()
    job.claude()
    job.finish()
    return {"changed_files": job.changed_files, "events": job.events, "aborted": job.aborted}


# ============================================================
# Companion entry point
# ============================================================

def main(argv=None):
    parser = argparse.ArgumentParser(description="Import local AI agent usage into the Digital Activity archive")
    parser.add_argument("--home", default=str(Path.home()))
    args = parser.parse_args(argv)
    os.umask(0o077)
    # Background work must not compete with the shell for CPU.
    try:
        os.nice(10)
    except OSError:
        pass
    path = archive_path()
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with open(path.with_name("ai-import.lock"), "a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print(json.dumps({"busy": True}), flush=True)
            return 0
        db = connect(path)
        try:
            result = run(db, args.home)
        finally:
            db.close()
    print(json.dumps(result), flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:
        print(f"Digital Activity AI import: {error}", file=sys.stderr)
        sys.exit(1)
