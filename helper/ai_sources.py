"""Read-only access to local Codex and Claude Code history for the AI Activity importer.

Why: discovery, decompression, line splitting, timestamps and opaque keys are
shared by both provider parsers. Source files are only ever opened for reading
and Codex's catalog database only through a read-only SQLite URI. Stored keys
are SHA-256 digests, so session, response and file identifiers, and paths,
never enter the archive. Depends on the standard library; compressed rollouts
need Python's compression.zstd or the zstd command.
"""

import datetime as dt
import hashlib
from pathlib import Path
import shutil
import sqlite3
import subprocess

try:
    from compression import zstd as _zstd
except ImportError:  # Python < 3.14
    _zstd = None


class UnsupportedCompression(Exception):
    pass


# ============================================================
# Discovery
# ============================================================

def codex_homes(home):
    """~/.codex plus sibling ~/.codex-* homes that contain session history."""
    candidates = [Path(home) / ".codex", *sorted(Path(home).glob(".codex-*"))]
    return [path for path in candidates if (path / "sessions").is_dir() or (path / "archived_sessions").is_dir()]


def codex_files(codex_home):
    codex_home = Path(codex_home)
    files = []
    for pattern in ("sessions/**/rollout-*.jsonl", "sessions/**/rollout-*.jsonl.zst",
                    "archived_sessions/rollout-*.jsonl", "archived_sessions/rollout-*.jsonl.zst"):
        files += codex_home.glob(pattern)
    return sorted(path for path in files if path.is_file())


def claude_dirs(home):
    path = Path(home) / ".claude"
    return [path] if (path / "projects").is_dir() else []


def claude_files(config_dir):
    return sorted(path for path in Path(config_dir).glob("projects/**/*.jsonl") if path.is_file())


def compression_supported():
    return _zstd is not None or shutil.which("zstd") is not None


# ============================================================
# Reading
# ============================================================

def file_identity(path):
    status = Path(path).stat()
    return status.st_size, status.st_mtime_ns, status.st_ino


def read_bytes(path):
    """Whole decompressed content; the original file is opened read-only."""
    path = Path(path)
    data = path.read_bytes()
    if path.suffix != ".zst":
        return data
    if _zstd is not None:
        return _zstd.decompress(data)
    if shutil.which("zstd"):
        return subprocess.run(["zstd", "-dcq"], input=data, capture_output=True, check=True).stdout
    raise UnsupportedCompression()


def split_lines(data):
    """Complete lines and whether the final line is still being written."""
    lines = data.split(b"\n")
    incomplete = bool(lines and lines[-1].strip())
    if incomplete:
        lines = lines[:-1]
    return [line for line in lines if line.strip()], incomplete


def connect_read_only(path):
    """SQLite connection that cannot write; WAL readers still share the -shm index."""
    db = sqlite3.connect(Path(path).absolute().as_uri() + "?mode=ro", uri=True, timeout=5)
    db.execute("PRAGMA query_only = ON")
    return db


# ============================================================
# Time and keys
# ============================================================

def parse_time(value):
    if not isinstance(value, str) or not value:
        return None
    try:
        stamp = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return stamp if stamp.tzinfo else None


def time_fields(stamp):
    """UTC milliseconds plus the local calendar day and hour used by statistics."""
    local = stamp.astimezone()
    return int(stamp.timestamp() * 1000), local.date().isoformat(), local.hour


def rank_time(stamp):
    """Fixed-width UTC milliseconds so ranks compare as text; unknown times sort last."""
    return f"{int(stamp.timestamp() * 1000):015d}" if stamp else "9" * 15


def digest(*parts):
    return hashlib.sha256("\x1f".join(str(part) for part in parts).encode()).hexdigest()[:32]
