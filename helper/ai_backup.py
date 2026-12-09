"""AI Activity section of version-12 and 13 backups, restore validation, preservation and deletion.

Why: Claude Code deletes its own logs after 30 days, so imported records,
lineage, accounts, periods and bills travel in backups. Per-file parse state
is left out and rebuilt by the next import. Restoring an older backup keeps the
live AI Activity data instead of erasing it. Version 13 adds each bill's plan
preset and VAT snapshot; version-12 bills restore with none recorded, never an
inferred one. Every restore or deletion changes the import generation so a
running importer stops instead of writing over it. Depends on ai_schema.py,
ai_plans.py and ai_accounts.py.
"""

import json
import re
import time

from ai_accounts import OPEN_END, overlaps
from ai_plans import consistent
from ai_schema import ACCOUNT_OWNERS, EVENT_COLUMNS, IMPORTED_TABLES, MANUAL_TABLES, PROVIDERS, REBUILDABLE_TABLES

ACCOUNT_COLUMNS = ("id", "name", "owner", "created")
PERIOD_COLUMNS = ("id", "account_id", "provider", "start", "end")
LEGACY_BILL_COLUMNS = ("id", "account_id", "plan", "start", "end", "amount_cents", "currency", "payer")
BILL_COLUMNS = (*LEGACY_BILL_COLUMNS, "preset", "tax_mode", "tax_rate_bp", "tax_cents")
PRESET = re.compile(r"[a-z0-9][a-z0-9-]{0,39}")
DATE = re.compile(r"\d{4}-\d{2}-\d{2}")
DIGEST = re.compile(r"[0-9a-f]{32}")


# ============================================================
# Backup
# ============================================================

def write_backup(db, stream):
    """Stream the AI section; the caller holds the read transaction."""
    stream.write('{"columns":' + json.dumps(EVENT_COLUMNS) + ',"records":[')
    for index, row in enumerate(db.execute(f"SELECT {','.join(EVENT_COLUMNS)} FROM ai_records ORDER BY provider,kind,key")):
        stream.write(("," if index else "") + json.dumps(list(row), ensure_ascii=False))
    stream.write('],"lineage":' + json.dumps([list(row) for row in db.execute("SELECT child,parent FROM ai_lineage")]))
    for name, table, columns in (("accounts", "ai_accounts", ACCOUNT_COLUMNS), ("periods", "ai_periods", PERIOD_COLUMNS),
                                 ("bills", "ai_bills", BILL_COLUMNS)):
        rows = [dict(zip(columns, row)) for row in db.execute(f"SELECT {','.join(columns)} FROM {table}")]
        stream.write(f',"{name}":' + json.dumps(rows, ensure_ascii=False))
    floor = db.execute("SELECT value FROM metadata WHERE key='ai_floor_ms'").fetchone()
    stream.write(',"floor_ms":' + json.dumps(int(floor[0]) if floor else 0) + "}")


# ============================================================
# Restore
# ============================================================

def _text(value, limit, pattern=None):
    if not isinstance(value, str) or len(value) > limit or not all(char.isprintable() for char in value):
        return False
    return pattern is None or bool(pattern.fullmatch(value))


def _count(value, nullable=True):
    return (value is None and nullable) or (type(value) is int and 0 <= value <= 2**53)


def valid_record(row):
    record = dict(zip(EVENT_COLUMNS, row))
    return (len(row) == len(EVENT_COLUMNS) and record["provider"] in PROVIDERS and record["kind"] in ("response", "prompt")
            and all(_text(record[name], 32, DIGEST) for name in ("key", "file_key", "session_key"))
            and record["session_kind"] in ("main", "subagent", "review") and _text(record["scope"], 32)
            and _text(record["rank"], 160) and _count(record["ts_ms"], False) and _text(record["day"], 10, DATE)
            and type(record["hour"]) is int and 0 <= record["hour"] <= 23
            and all(record[name] is None or _text(record[name], 200) for name in ("model", "client", "effort"))
            and all(_count(record[name]) for name in ("input", "cache_read", "cache_write", "output", "reasoning"))
            and record["derived"] in (0, 1))


def restore(candidate, section, version):
    """Validate the AI section into the candidate archive; any defect rejects the whole restore."""
    if not isinstance(section, dict) or section.get("columns") != list(EVENT_COLUMNS):
        raise ValueError("Invalid AI Activity backup")
    records, lineage = section.get("records"), section.get("lineage")
    if not isinstance(records, list) or not isinstance(lineage, list) or not _count(section.get("floor_ms"), False):
        raise ValueError("Invalid AI Activity backup")
    if any(not isinstance(row, list) or not valid_record(row) for row in records):
        raise ValueError("Invalid AI Activity record")
    if any(not isinstance(pair, list) or len(pair) != 2 or not all(_text(item, 32, DIGEST) for item in pair) for pair in lineage):
        raise ValueError("Invalid AI Activity lineage")
    accounts = _rows(section.get("accounts"), ACCOUNT_COLUMNS)
    periods = _rows(section.get("periods"), PERIOD_COLUMNS)
    bills = _rows(section.get("bills"), BILL_COLUMNS if version >= 13 else LEGACY_BILL_COLUMNS)
    bills = [{"preset": None, "tax_mode": None, "tax_rate_bp": None, "tax_cents": None, **row} for row in bills]
    _validate_manual(accounts, periods, bills)
    candidate.executemany(f"INSERT INTO ai_records({','.join(EVENT_COLUMNS)}) VALUES ({','.join('?' * len(EVENT_COLUMNS))})", records)
    candidate.executemany("INSERT INTO ai_lineage VALUES (?,?)", lineage)
    for table, columns, rows in (("ai_accounts", ACCOUNT_COLUMNS, accounts), ("ai_periods", PERIOD_COLUMNS, periods),
                                 ("ai_bills", BILL_COLUMNS, bills)):
        candidate.executemany(f"INSERT INTO {table}({','.join(columns)}) VALUES ({','.join('?' * len(columns))})",
                              [tuple(row[column] for column in columns) for row in rows])
    candidate.execute("INSERT OR REPLACE INTO metadata VALUES ('ai_floor_ms',?)", (str(section["floor_ms"]),))


def _rows(value, columns):
    if not isinstance(value, list) or any(not isinstance(row, dict) or set(row) != set(columns) for row in value):
        raise ValueError("Invalid AI account backup")
    return value


def _validate_manual(accounts, periods, bills):
    ids = {row["id"] for row in accounts}
    if len(ids) != len(accounts) or any(not _text(row["id"], 32, DIGEST) or not _text(row["name"], 80) or not row["name"]
                                        or row["owner"] not in ACCOUNT_OWNERS or not _text(row["created"], 10, DATE)
                                        for row in accounts):
        raise ValueError("Invalid AI account backup")
    seen = {provider: [] for provider in PROVIDERS}
    for row in periods:
        if (not _text(row["id"], 32, DIGEST) or row["account_id"] not in ids or row["provider"] not in PROVIDERS
                or not _text(row["start"], 10, DATE) or not (row["end"] is None or _text(row["end"], 10, DATE))
                or (row["end"] or OPEN_END) < row["start"] or overlaps(seen[row["provider"]], row["start"], row["end"])):
            raise ValueError("Invalid AI activity period backup")
        seen[row["provider"]].append((row["start"], row["end"]))
    covered = {}
    for row in bills:
        if (not _text(row["id"], 32, DIGEST) or row["account_id"] not in ids or not _text(row["plan"], 80)
                or not _text(row["start"], 10, DATE) or not _text(row["end"], 10, DATE) or row["end"] < row["start"]
                or not _count(row["amount_cents"], False) or not _text(row["currency"], 3, re.compile("[A-Z]{3}"))
                or not _text(row["payer"], 80) or not (row["preset"] is None or _text(row["preset"], 40, PRESET))
                or not (row["tax_rate_bp"] is None or type(row["tax_rate_bp"]) is int)
                or not (row["tax_cents"] is None or _count(row["tax_cents"], False))
                or not consistent(row["amount_cents"], row["tax_mode"], row["tax_rate_bp"], row["tax_cents"])
                or overlaps(covered.setdefault(row["account_id"], []), row["start"], row["end"])):
            raise ValueError("Invalid AI bill backup")
        covered[row["account_id"]].append((row["start"], row["end"]))


def preserve(live, candidate):
    """Restoring a backup older than version 12 keeps the live AI Activity data as it is."""
    for table in (*MANUAL_TABLES[::-1], *IMPORTED_TABLES, *REBUILDABLE_TABLES):
        columns = [row[1] for row in live.execute(f"PRAGMA table_info({table})")]
        rows = live.execute(f"SELECT {','.join(columns)} FROM {table}").fetchall()
        candidate.executemany(f"INSERT INTO {table}({','.join(columns)}) VALUES ({','.join('?' * len(columns))})", rows)
    for key in ("ai_floor_ms", "ai_last_import"):
        row = live.execute("SELECT value FROM metadata WHERE key=?", (key,)).fetchone()
        if row:
            candidate.execute("INSERT OR REPLACE INTO metadata VALUES (?,?)", (key, row[0]))


def next_generation(live, target):
    """A new import generation makes any running importer stop before its next write."""
    row = live.execute("SELECT value FROM metadata WHERE key='ai_generation'").fetchone()
    target.execute("INSERT OR REPLACE INTO metadata VALUES ('ai_generation',?)", (str(int(row[0]) + 1 if row else 1),))


# ============================================================
# Deletion
# ============================================================

def clear(db):
    """Delete all AI Activity data. History older than now is not imported again."""
    next_generation(db, db)
    for table in (*MANUAL_TABLES, *IMPORTED_TABLES, *REBUILDABLE_TABLES):
        db.execute(f"DELETE FROM {table}")
    db.execute("INSERT OR REPLACE INTO metadata VALUES ('ai_floor_ms',?)", (str(int(time.time() * 1000)),))
    db.execute("DELETE FROM metadata WHERE key='ai_last_import'")
