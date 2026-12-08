"""Manual AI accounts, activity periods and bills, and attribution of usage to accounts.

Why: account ownership of usage is never inferred. Usage on a local day belongs
to the account whose activity period for that agent covers the day; otherwise
it stays Unassigned. Periods of one agent never overlap, so each day has at most
one active account per agent. Bills are dated records only and never assign
usage. Deleting an account removes its periods and bills, never usage rows.
Depends on ai_schema.py and the archive store.
"""

ALL, UNASSIGNED = "", "unassigned"


# ============================================================
# Attribution
# ============================================================

def period_clause(periods):
    """SQL matching records on days covered by the given (provider, start, end) periods."""
    if not periods:
        return "0", []
    parts, params = [], []
    for provider, start, end in periods:
        parts.append("(provider=? AND day>=? AND day<=?)")
        params += [provider, start, end or "9999-12-31"]
    return "(" + " OR ".join(parts) + ")", params


def account_clause(db, account):
    """SQL restricting records to one account, to Unassigned days, or to everything."""
    if account == ALL:
        return "1", []
    if account == UNASSIGNED:
        clause, params = period_clause(db.execute("SELECT provider,start,end FROM ai_periods").fetchall())
        return f"NOT {clause}", params
    if not db.execute("SELECT 1 FROM ai_accounts WHERE id=?", (account,)).fetchone():
        raise ValueError("Unknown account")
    return period_clause(db.execute("SELECT provider,start,end FROM ai_periods WHERE account_id=?", (account,)).fetchall())
