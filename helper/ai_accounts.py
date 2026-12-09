"""Manual AI accounts, activity periods and bills, and attribution of usage to accounts.

Why: account ownership of usage is never inferred. Usage on a local day belongs
to the account whose activity period for that agent covers the day; otherwise
it stays Unassigned. Periods of one agent never overlap, so each day has at most
one active account per agent. Bills are dated records only and never assign
usage. A bill stores what was saved (amount charged, optional plan preset and
VAT snapshot) and is never repriced. Deleting an account removes its periods
and bills, never usage rows. Depends on ai_schema.py, ai_plans.py and the
archive store.
"""

import datetime as dt
import re
import uuid

from ai_plans import PRESET_IDS, PRESETS, TAX_MODES, VAT_BP, vat
from ai_schema import ACCOUNT_OWNERS, PROVIDERS
from store import parse_date

ALL, UNASSIGNED = "", "unassigned"
OPEN_END = "9999-12-31"
GAP_LIMIT = 50


# ============================================================
# Attribution
# ============================================================

def period_clause(periods):
    """SQL matching records on days covered by the given (provider, start, end) periods."""
    if not periods:
        return "0", []
    parts, params = [], []
    for provider, start, end in periods:
        # Unary + keeps SQLite on the covering report index: one scan instead of a table lookup per record.
        parts.append("(+provider=? AND day>=? AND day<=?)")
        params += [provider, start, end or OPEN_END]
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


def unassigned_ranges(db):
    """Recent stretches of activity no period covers, split only where another period begins."""
    periods = {provider: [] for provider in PROVIDERS}
    for provider, start, end in db.execute("SELECT provider,start,end FROM ai_periods"):
        periods[provider].append((start, end or OPEN_END))
    clause, params = account_clause(db, UNASSIGNED)
    ranges = []
    for provider in PROVIDERS:
        current = None
        for day, responses in db.execute(f"""SELECT day,SUM(kind='response') FROM ai_records WHERE provider=? AND {clause}
                                             GROUP BY day ORDER BY day""", [provider, *params]):
            if current and not any(start <= day and end >= current["end"] for start, end in periods[provider]):
                current["end"], current["responses"] = day, current["responses"] + responses
                continue
            current = {"provider": provider, "start": day, "end": day, "responses": responses}
            ranges.append(current)
    ranges.sort(key=lambda item: item["end"], reverse=True)
    return ranges[:GAP_LIMIT]


# ============================================================
# Validation
# ============================================================

def label(value, limit, message):
    if not isinstance(value, str) or not value.strip() or len(value.strip()) > limit \
            or not all(char.isprintable() for char in value):
        raise ValueError(message)
    return value.strip()


def record_id(value, table, db):
    if not isinstance(value, str) or not re.fullmatch("[0-9a-f]{32}", value) \
            or not db.execute(f"SELECT 1 FROM {table} WHERE id=?", (value,)).fetchone():
        raise ValueError("This record no longer exists")
    return value


def date_range(start, end, open_end):
    start = parse_date(start).isoformat()
    if end is None and open_end:
        return start, None
    end = parse_date(end).isoformat()
    if end < start:
        raise ValueError("The end date must not be before the start date")
    return start, end


def overlaps(rows, start, end):
    return any(other_start <= (end or OPEN_END) and (other_end or OPEN_END) >= start for other_start, other_end in rows)


def amount(value):
    if type(value) is not int or not 0 <= value <= 10**12:
        raise ValueError("Enter an amount")
    return value


def bill_terms(entered, preset, tax_mode):
    """(amount charged, preset, tax mode, tax rate, tax) for an amount as entered in the bill form."""
    if preset is not None and preset not in PRESET_IDS:
        raise ValueError("Choose a listed plan or a custom amount")
    if tax_mode is not None and tax_mode not in TAX_MODES:
        raise ValueError("Unknown VAT choice")
    _, tax, total = vat(amount(entered), tax_mode)
    if total > 10**12:
        raise ValueError("Enter an amount")
    return total, preset, tax_mode, VAT_BP if tax_mode else None, tax


def currency(value):
    if not isinstance(value, str) or not re.fullmatch("[A-Z]{3}", value):
        raise ValueError("Use a three-letter currency code")
    return value


# ============================================================
# Management
# ============================================================

def listing(db):
    accounts = [dict(row) for row in db.execute("SELECT * FROM ai_accounts ORDER BY name COLLATE NOCASE,id")]
    for account in accounts:
        account["periods"] = [dict(row) for row in db.execute(
            "SELECT id,provider,start,end FROM ai_periods WHERE account_id=? ORDER BY start DESC", (account["id"],))]
        account["bills"] = [dict(row) for row in db.execute(
            """SELECT id,plan,start,end,amount_cents,currency,payer,preset,tax_mode,tax_rate_bp,tax_cents
               FROM ai_bills WHERE account_id=? ORDER BY start DESC""", (account["id"],))]
        spent = {}
        for bill in account["bills"]:
            spent[bill["currency"]] = spent.get(bill["currency"], 0) + bill["amount_cents"]
        account["spent"] = [{"currency": code, "amount_cents": total} for code, total in sorted(spent.items())]
    return {"accounts": accounts, "unassigned": unassigned_ranges(db), "presets": PRESETS, "vat_bp": VAT_BP}


def manage(db, request):
    operation = request.get("operation")
    with db:
        db.execute("BEGIN IMMEDIATE")
        if operation == "ai_account_save":
            save_account(db, request)
        elif operation == "ai_account_delete":
            if request.get("confirm") is not True:
                raise ValueError("Deleting an account requires confirmation")
            db.execute("DELETE FROM ai_accounts WHERE id=?", (record_id(request.get("id"), "ai_accounts", db),))
        elif operation == "ai_period_save":
            save_period(db, request)
        elif operation == "ai_period_delete":
            db.execute("DELETE FROM ai_periods WHERE id=?", (record_id(request.get("id"), "ai_periods", db),))
        elif operation == "ai_bill_save":
            save_bill(db, request)
        elif operation == "ai_bill_delete":
            db.execute("DELETE FROM ai_bills WHERE id=?", (record_id(request.get("id"), "ai_bills", db),))
        elif operation != "ai_accounts":
            raise ValueError("Unknown AI account operation")
        return {"request_token": request.get("request_token"), **listing(db)}


def save_account(db, request):
    name = label(request.get("name"), 80, "Enter an account name")
    owner = request.get("owner")
    if owner not in ACCOUNT_OWNERS:
        raise ValueError("Choose who owns the account")
    if request.get("id"):
        db.execute("UPDATE ai_accounts SET name=?,owner=? WHERE id=?", (name, owner, record_id(request["id"], "ai_accounts", db)))
    else:
        db.execute("INSERT INTO ai_accounts VALUES (?,?,?,?)", (uuid.uuid4().hex, name, owner, dt.date.today().isoformat()))


def save_period(db, request):
    account = record_id(request.get("account_id"), "ai_accounts", db)
    provider = request.get("provider")
    if provider not in PROVIDERS:
        raise ValueError("Choose an agent")
    start, end = date_range(request.get("start"), request.get("end"), open_end=True)
    period = record_id(request["id"], "ai_periods", db) if request.get("id") else uuid.uuid4().hex
    others = db.execute("SELECT start,end FROM ai_periods WHERE provider=? AND id!=?", (provider, period)).fetchall()
    if overlaps(others, start, end):
        raise ValueError("Another account is already active for this agent during these dates")
    db.execute("""INSERT INTO ai_periods VALUES (?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET
                  account_id=excluded.account_id,provider=excluded.provider,start=excluded.start,end=excluded.end""",
               (period, account, provider, start, end))


def save_bill(db, request):
    """amount_cents is the amount as entered: the price before VAT when tax_mode is "added", else the amount charged."""
    account = record_id(request.get("account_id"), "ai_accounts", db)
    start, end = date_range(request.get("start"), request.get("end"), open_end=False)
    bill = record_id(request["id"], "ai_bills", db) if request.get("id") else uuid.uuid4().hex
    others = db.execute("SELECT start,end FROM ai_bills WHERE account_id=? AND id!=?", (account, bill)).fetchall()
    if overlaps(others, start, end):
        raise ValueError("Another bill for this account already covers these dates")
    total, preset, tax_mode, rate, tax = bill_terms(request.get("amount_cents"), request.get("preset"), request.get("tax_mode"))
    values = (label(request.get("plan"), 80, "Enter a plan name"), start, end, total,
              currency(request.get("currency")), label(request.get("payer"), 80, "Enter who paid"), preset, tax_mode, rate, tax)
    db.execute("""INSERT INTO ai_bills(id,account_id,plan,start,end,amount_cents,currency,payer,preset,tax_mode,tax_rate_bp,tax_cents)
                  VALUES (?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET
                  account_id=excluded.account_id,plan=excluded.plan,start=excluded.start,end=excluded.end,
                  amount_cents=excluded.amount_cents,currency=excluded.currency,payer=excluded.payer,preset=excluded.preset,
                  tax_mode=excluded.tax_mode,tax_rate_bp=excluded.tax_rate_bp,tax_cents=excluded.tax_cents""",
               (bill, account, *values))
