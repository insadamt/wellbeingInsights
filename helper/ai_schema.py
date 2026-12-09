"""AI Activity archive tables (schema 12, bill terms in 13, report index in 14): imported Codex and Claude Code usage, accounts and bills.

Why: keeps per-copy parse results (`ai_events`) separate from the counted
winner of each response or prompt key (`ai_records`), so reimports, compressed
or archived copies and forks never double count, and history survives after
the agents delete their own logs. A Codex turn belongs to the earliest session
containing it (`ai_turns`); its copies in later sessions are never counted. Accounts, activity periods and bills are
manual records; usage rows never reference them, so deleting an account cannot
delete usage. Schema 13 adds nullable bill terms (plan preset and VAT snapshot);
NULL means none was recorded, so bills saved before it keep their exact values.
Schema 14 only swaps the day index for one covering every report column.
Depends only on SQLite.
"""

PROVIDERS = ("codex", "claude")
RULES_VERSION = 1
TOKEN_COLUMNS = ("input", "cache_read", "cache_write", "output", "reasoning")
EVENT_COLUMNS = ("provider", "kind", "key", "file_key", "session_key", "session_kind", "scope", "rank", "ts_ms", "day", "hour",
                 "model", "client", "effort", *TOKEN_COLUMNS, "derived")
ACCOUNT_OWNERS = ("personal", "company", "other")
REPORT_COLUMNS = ("day", "provider", "kind", "derived", "session_kind", "model", "hour", "session_key",
                  "input", "cache_read", "cache_write", "output")
REPORT_INDEX_MIGRATION = ("DROP INDEX IF EXISTS ai_records_day",)
MANUAL_TABLES = ("ai_bills", "ai_periods", "ai_accounts")
IMPORTED_TABLES = ("ai_records", "ai_lineage")
REBUILDABLE_TABLES = ("ai_turns", "ai_events", "ai_files")
OWNER_WIDTH = 48
# Columns added by schema 13, in both the table definition and the migration of schema-12 archives.
BILL_TERMS = (
    "preset TEXT CHECK(preset IS NULL OR length(preset) BETWEEN 1 AND 40)",
    "tax_mode TEXT CHECK(tax_mode IS NULL OR tax_mode IN ('added','included'))",
    "tax_rate_bp INTEGER CHECK(tax_rate_bp IS NULL OR tax_rate_bp BETWEEN 1 AND 10000)",
    "tax_cents INTEGER CHECK(tax_cents IS NULL OR tax_cents BETWEEN 0 AND amount_cents)",
)
BILL_TERMS_MIGRATION = tuple(f"ALTER TABLE ai_bills ADD COLUMN {column}" for column in BILL_TERMS)

_USAGE = """provider TEXT NOT NULL CHECK(provider IN ('codex','claude')),
       kind TEXT NOT NULL CHECK(kind IN ('response','prompt')), key TEXT NOT NULL,
       file_key TEXT NOT NULL, session_key TEXT NOT NULL,
       session_kind TEXT NOT NULL CHECK(session_kind IN ('main','subagent','review')),
       scope TEXT NOT NULL DEFAULT '', rank TEXT NOT NULL,
       ts_ms INTEGER NOT NULL, day TEXT NOT NULL, hour INTEGER NOT NULL CHECK(hour BETWEEN 0 AND 23),
       model TEXT, client TEXT, effort TEXT,
       input INTEGER CHECK(input>=0), cache_read INTEGER CHECK(cache_read>=0),
       cache_write INTEGER CHECK(cache_write>=0), output INTEGER CHECK(output>=0),
       reasoning INTEGER CHECK(reasoning>=0), derived INTEGER NOT NULL CHECK(derived IN (0,1))"""

SCHEMA = (
    """CREATE TABLE IF NOT EXISTS ai_files(
       file_key TEXT PRIMARY KEY, provider TEXT NOT NULL, size INTEGER NOT NULL, mtime_ns INTEGER NOT NULL,
       inode INTEGER NOT NULL, rules INTEGER NOT NULL, session_key TEXT NOT NULL DEFAULT '',
       state TEXT NOT NULL, diagnostics TEXT NOT NULL, scanned_ms INTEGER NOT NULL)""",
    f"CREATE TABLE IF NOT EXISTS ai_events({_USAGE}, PRIMARY KEY(file_key,kind,key)) WITHOUT ROWID",
    "CREATE INDEX IF NOT EXISTS ai_events_key ON ai_events(provider,kind,key,rank)",
    "CREATE INDEX IF NOT EXISTS ai_events_scope ON ai_events(scope)",
    # Codex turns per file and the session (start time | session digest) that contains them.
    """CREATE TABLE IF NOT EXISTS ai_turns(turn TEXT NOT NULL, file_key TEXT NOT NULL, owner TEXT NOT NULL,
       PRIMARY KEY(turn,file_key)) WITHOUT ROWID""",
    "CREATE INDEX IF NOT EXISTS ai_turns_file ON ai_turns(file_key)",
    f"CREATE TABLE IF NOT EXISTS ai_records({_USAGE}, PRIMARY KEY(provider,kind,key)) WITHOUT ROWID",
    # Covers every column the reports read, so a long period is one index scan instead of a lookup
    # into the table per record (schema 14; it replaces the narrower ai_records_day).
    f"CREATE INDEX IF NOT EXISTS ai_records_report ON ai_records({', '.join(REPORT_COLUMNS)})",
    "CREATE INDEX IF NOT EXISTS ai_records_provider ON ai_records(provider,day)",
    "CREATE TABLE IF NOT EXISTS ai_lineage(child TEXT NOT NULL, parent TEXT NOT NULL, PRIMARY KEY(child,parent)) WITHOUT ROWID",
    """CREATE TABLE IF NOT EXISTS ai_accounts(
       id TEXT PRIMARY KEY, name TEXT NOT NULL, owner TEXT NOT NULL CHECK(owner IN ('personal','company','other')),
       created TEXT NOT NULL)""",
    """CREATE TABLE IF NOT EXISTS ai_periods(
       id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES ai_accounts(id) ON DELETE CASCADE,
       provider TEXT NOT NULL CHECK(provider IN ('codex','claude')), start TEXT NOT NULL, end TEXT,
       CHECK(end IS NULL OR end>=start))""",
    "CREATE INDEX IF NOT EXISTS ai_periods_provider ON ai_periods(provider,start)",
    """CREATE TABLE IF NOT EXISTS ai_bills(
       id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES ai_accounts(id) ON DELETE CASCADE,
       plan TEXT NOT NULL, start TEXT NOT NULL, end TEXT NOT NULL CHECK(end>=start),
       amount_cents INTEGER NOT NULL CHECK(amount_cents>=0), currency TEXT NOT NULL, payer TEXT NOT NULL,
       """ + ", ".join(BILL_TERMS) + ")",
    "CREATE INDEX IF NOT EXISTS ai_bills_account ON ai_bills(account_id,start)",
)
