"""AI Activity statistics: period totals, comparisons, history charts, agents, models and import status.

Why: every figure is computed from the counted records (`ai_records`) for the
exact filtered set, so distinct sessions are correct for any period, agent,
model or account, and are never summed from smaller periods. Calculated
(derived) values are always returned separately from recorded ones, and token
categories an agent does not report are null, never zero. The estimated API
cost is priced from the same filtered records, per period, per chart bucket and
against the previous period (its lower estimate). A period still in progress is
compared with the previous one only up to the same day and hour; charts also
carry the whole previous period, a weekday-by-hour rhythm and a year of days.
Depends on periods.py, pacing.py, patterns.py, ai_accounts.py, ai_pricing.py and
the archive store.
"""

import datetime as dt
import json

from ai_accounts import ALL, UNASSIGNED, account_clause, manage as manage_accounts
import ai_pricing
from ai_schema import PROVIDERS
from pacing import bucket_sql, comparison_basis, current_hour, grouped, hour_cut, marked, range_sql, trend_entries, trend_windows, whole_before
from patterns import aligned, bucket_keys, bucket_sql as chart_bucket, calendar, recorded_days, resolution, rhythm
from periods import periods
from store import metadata, parse_date

VIEWS = ("overview", "agents", "models", "model", "status")
TOKENS = ("input", "cache_read", "cache_write", "output")
TOP_MODELS = 6
TOKEN_SUM = "SUM(CASE WHEN kind='response' THEN COALESCE(input,0)+COALESCE(cache_read,0)+COALESCE(cache_write,0)+COALESCE(output,0) END)"


# ============================================================
# Filters
# ============================================================

def scope(db, request):
    """Shared WHERE clause (without dates) for the agent, account and model filters."""
    provider, account, model = request.get("provider", ""), request.get("account", ALL), request.get("model", "")
    if provider not in ("", *PROVIDERS):
        raise ValueError("Unknown agent")
    if not isinstance(account, str) or not isinstance(model, str) or len(model) > 200:
        raise ValueError("Invalid filter")
    clause, params = account_clause(db, account)
    if provider:
        # Unary + keeps SQLite on the covering report index instead of the narrower (provider,day) one.
        clause, params = f"{clause} AND +provider=?", [*params, provider]
    if model:
        clause, params = f"{clause} AND kind='response' AND model=?", [*params, model]
    return clause, params


def where(base, start, end, cut=""):
    """Date range plus filters; `cut` is the optional hour limit of a paced previous window."""
    clause, params = base
    return f"day BETWEEN ? AND ?{cut} AND {clause}", [str(start), str(end), *params]


# ============================================================
# Working copy
# ============================================================

ROLLUP = "ai_rollup"
_GROUPS = ("day", "hour", "provider", "kind", "derived", "session_kind", "session_key", "model")


def roll_up(db, first, last):
    """Compact temporary copy of the records of some days: one row per hour, session and model, `n` records each.

    A report reads its records a dozen times (totals, costs, chart, comparison, trend, breakdowns), which on
    the records themselves is a dozen long index scans. Splitting the rows by which counts are missing keeps
    "not reported" apart from zero, and by prompt size keeps every record in its own price band, so every
    figure stays exactly what the records give.
    """
    keys = ",".join(_GROUPS)
    missing = ",".join(f"{name} IS NULL" for name in TOKENS)
    db.execute(f"DROP TABLE IF EXISTS temp.{ROLLUP}")
    db.execute(f"""CREATE TEMP TABLE {ROLLUP} AS SELECT {keys},{ai_pricing.band_sql()} AS band,COUNT(*) AS n,
                       {",".join(f"SUM({name}) AS {name}" for name in TOKENS)}
                   FROM ai_records WHERE day BETWEEN ? AND ? GROUP BY {keys},band,{missing}""", (str(first), str(last)))


# ============================================================
# Totals
# ============================================================

def _token_sums(prefix=""):
    parts = []
    for name in TOKENS:
        parts.append(f"SUM(CASE WHEN kind='response' AND derived=0 THEN {name} END) AS {prefix}direct_{name}")
        parts.append(f"SUM(CASE WHEN kind='response' AND derived=1 THEN {name} END) AS {prefix}derived_{name}")
    return ",".join(parts)


def _tokens(row, part):
    values = {name: row[f"{part}_{name}"] for name in TOKENS}
    values["total"] = sum(value or 0 for value in values.values())
    return values


def _combined(direct, derived):
    result = {}
    for name in TOKENS:
        result[name] = None if direct[name] is None and derived[name] is None else (direct[name] or 0) + (derived[name] or 0)
    result["total"] = direct["total"] + derived["total"]
    return result


def totals(db, base, start, end, cut=""):
    clause, params = where(base, start, end, cut)
    row = db.execute(f"""SELECT COUNT(DISTINCT CASE WHEN session_kind='main' THEN session_key END) AS sessions,
                                COALESCE(SUM(n*(kind='prompt' AND derived=0)),0) AS prompts,
                                COALESCE(SUM(n*(kind='prompt' AND derived=1)),0) AS prompts_derived,
                                COALESCE(SUM(n*(kind='response' AND derived=0)),0) AS responses,
                                COALESCE(SUM(n*(kind='response' AND derived=1)),0) AS responses_derived,
                                {_token_sums()}
                         FROM {ROLLUP} WHERE {clause}""", params).fetchone()
    direct, derived = _tokens(row, "direct"), _tokens(row, "derived")
    return {"sessions": row["sessions"], "prompts": row["prompts"] + row["prompts_derived"],
            "prompts_derived": row["prompts_derived"], "responses": row["responses"] + row["responses_derived"],
            "responses_derived": row["responses_derived"], "tokens": _combined(direct, derived),
            "tokens_derived": derived}


def _cost_groups(db, base, start, end, bucket="''", cut=""):
    clause, params = where(base, start, end, cut)
    return db.execute(f"""SELECT {bucket} AS bucket,provider,model,derived,band,
                                   (input IS NULL OR cache_read IS NULL OR output IS NULL) AS missing_core,
                                   (cache_write IS NULL) AS missing_write, SUM(n) AS responses,
                                   SUM(input) AS input, SUM(cache_read) AS cache_read,
                                   SUM(cache_write) AS cache_write, SUM(output) AS output
                            FROM {ROLLUP} WHERE kind='response' AND {clause}
                            GROUP BY bucket,provider,model,derived,band,missing_core,missing_write""", params)


def cost(db, base, start, end, cut=""):
    """Estimated API cost of the filtered responses, priced per model, prompt size and reported buckets."""
    return ai_pricing.estimate(dict(row) for row in _cost_groups(db, base, start, end, cut=cut))


def bucket_costs(db, base, start, end, expression):
    """Lower estimate per chart bucket in micro-dollars; None where nothing in a bucket could be priced."""
    grouped = {}
    for row in _cost_groups(db, base, start, end, expression):
        grouped.setdefault(row["bucket"], []).append(dict(row))
    return {key: ai_pricing.estimate(rows)["low_micros"] for key, rows in grouped.items()}


def cost_delta(current, previous):
    """Change of the lower estimate; None when either period has nothing priced."""
    if previous is None or current["low_micros"] is None or previous["low_micros"] is None:
        return None
    return delta(current["low_micros"], previous["low_micros"])


def delta(current, previous):
    if previous is None:
        return None
    change = current - previous
    return {"seconds": change, "percent": change * 100 / previous if previous else (0 if not change else None)}


def comparisons(current, previous, whole):
    """Change against the previous period; None when that period predates all imported history."""
    if previous is None:
        return {key: None for key in ("sessions", "prompts", "responses", "tokens")}
    pairs = {key: (current[key], previous[key]) for key in ("sessions", "prompts", "responses")}
    pairs["tokens"] = current["tokens"]["total"], previous["tokens"]["total"]
    return {key: marked(delta(*pair), whole) for key, pair in pairs.items()}


# ============================================================
# History chart
# ============================================================

def buckets(start, end, kind):
    """(SQL bucket expression, [(key, date, label, first day, last day)])."""
    unit = resolution(kind, start, end)
    keys = []
    for key, first, last in bucket_keys(unit, start, end):
        if unit == "hour":
            keys.append((key, f"{start}T{key:02d}:00", f"{key:02d}:00", first, last))
        else:
            # A yearly bucket is dated by its first day and named by its label.
            keys.append((key, str(first) if unit == "year" else key, key if unit == "year" else "", first, last))
    return chart_bucket(unit, "day"), keys


def chart(db, base, start, end, kind, today, earliest, now_hour, priced=False):
    expression, keys = buckets(start, end, kind)
    costs = bucket_costs(db, base, start, end, expression) if priced else {}
    clause, params = where(base, start, end)
    values = {row["bucket"]: dict(row) for row in db.execute(
        f"""SELECT {expression} AS bucket,
                   COUNT(DISTINCT CASE WHEN session_kind='main' THEN session_key END) AS sessions,
                   SUM(n*(kind='prompt')) AS prompts, SUM(n*(kind='response')) AS responses,
                   SUM(n*(kind='response' AND derived=1)) AS responses_derived,
                   SUM(CASE WHEN kind='response' THEN COALESCE(input,0)+COALESCE(cache_read,0)+COALESCE(cache_write,0)+COALESCE(output,0) END) AS tokens,
                   SUM(CASE WHEN kind='response' AND derived=1 THEN COALESCE(input,0)+COALESCE(cache_read,0)+COALESCE(cache_write,0)+COALESCE(output,0) END) AS tokens_derived
            FROM {ROLLUP} WHERE {clause} GROUP BY bucket""", params)}
    first = parse_date(earliest) if earliest else None
    points = []
    for key, date, label, bucket_start, bucket_end in keys:
        # Time before any imported history or still in the future is a gap, not a zero.
        known = first is not None and bucket_end >= first and bucket_start <= today
        if kind == "day" and bucket_start == today and int(key) > now_hour:
            known = False
        row = values.get(key)
        point = {"date": date, "label": label, **{name: (row[name] or 0) if row else (0 if known else None)
                 for name in ("sessions", "prompts", "responses", "responses_derived", "tokens", "tokens_derived")}}
        if priced:
            # Micro-dollars; a bucket whose responses all lack a published rate is a gap, not $0.
            point["cost"] = costs[key] if key in costs else (0 if known else None)
        points.append(point)
    return points


CHART_VALUES = ("sessions", "prompts", "responses", "tokens", "cost")


def chart_patterns(db, base, period, today, earliest, now_hour, points, priced):
    """The previous period's values beside each chart point, the hourly token rhythm and, for a year, tokens per day."""
    kind, start, end, before, before_end = period
    clause, params = base
    ghost = chart(db, base, before, before_end, kind, today, earliest, now_hour, priced) if before else []
    span = recorded_days(start, end, today, earliest)
    return {"ghost": aligned([{name: point.get(name) for name in CHART_VALUES} for point in ghost], points) if before else [],
            "rhythm": rhythm(db, ROLLUP, TOKEN_SUM, clause, params, span, "day") if kind != "day" else None,
            "calendar": calendar(db.execute(f"SELECT day,{TOKEN_SUM} FROM {ROLLUP} WHERE {clause} AND day BETWEEN ? AND ? GROUP BY day",
                                            (*params, str(start), str(end))), start, end) if kind == "year" else None}


def recorded_since(db, provider, start, end):
    """(first day anything here was recorded, first day all agents used in the period were).

    Each agent's logs begin on their own day. A month with two agents is not comparable with one that knew only the
    first, and one agent's days before its own first log are unknown, not empty.
    """
    first = {name: days["first_day"] for name, days in coverage(db).items() if days["first_day"] and provider in ("", name)}
    used = {name for name in first if db.execute("SELECT 1 FROM ai_records WHERE provider=? AND day BETWEEN ? AND ? LIMIT 1",
                                                 (name, str(start), str(end))).fetchone()}
    return min(first.values(), default=None), max((day for name, day in first.items() if name in used), default=min(first.values(), default=None))


def glance(db, request):
    """Token totals, their chart and the busiest models of a period, without pricing or per-agent breakdowns."""
    today = parse_date(request["today"])
    earliest = db.execute("SELECT MIN(day) FROM ai_records").fetchone()[0]
    period = periods(request, today, earliest)
    kind, start, end, before, before_end = period
    now_hour = current_hour(request, today)
    first, complete = recorded_since(db, "", start, min(end, today))
    basis = comparison_basis(*period, today, now_hour, hourly=True, recorded_from=complete, first_record=first,
                             whole=whole_before(request))
    base = scope(db, {})

    def tokens(first, last, cut=""):
        clause, params = where(base, first, last, cut)
        return db.execute(f"SELECT {TOKEN_SUM} FROM ai_records WHERE {clause}", params).fetchone()[0]

    def points(first, last):
        expression, keys = buckets(first, last, kind)
        clause, params = where(base, first, last)
        values = dict(tuple(row) for row in db.execute(f"SELECT {expression},{TOKEN_SUM} FROM ai_records WHERE {clause} GROUP BY 1", params))
        return [values.get(key) for key, *_ in keys]

    compared = basis.start is not None and earliest is not None and str(basis.end) >= earliest
    # The total, the bars and the busiest models all come from one pass over the period's records.
    expression, keys = buckets(start, end, kind)
    clause, params = where(base, start, end)
    bars, used = {}, {}
    for bucket, provider, model, amount in db.execute(f"SELECT {expression},provider,model,{TOKEN_SUM} FROM ai_records WHERE {clause} GROUP BY 1,2,3", params):
        if amount is None:  # only prompts, which carry no tokens
            continue
        bars[bucket] = bars.get(bucket, 0) + amount
        used[provider, model] = used.get((provider, model), 0) + amount
    current = [bars.get(key) for key, *_ in keys]
    ranked = sorted(((amount, provider, model) for (provider, model), amount in used.items()), key=lambda item: (-item[0], item[2] or ""))
    busiest = [{"provider": provider, "model": model, "tokens": amount} for amount, provider, model in ranked[:TOP_MODELS]]
    return {"total": sum(bars.values()) if bars else None, "previous": tokens(basis.start, basis.end, hour_cut(basis, "day")) if compared else None,
            "values": current, "ghost": aligned(points(before, before_end), len(current)) if before else [],
            "models": busiest, "recorded": earliest is not None, "basis": basis.payload()}


def period_trend(db, base, kind, start, today, earliest):
    """Full sessions, prompts, responses, tokens and lower cost (micro-dollars) of the seven periods ending with the selected one."""
    windows = trend_windows(kind, start)
    if not windows:
        return []
    case = bucket_sql("day", windows)
    clause, params = base
    rows = grouped(db, f"""SELECT {case},COUNT(DISTINCT CASE WHEN session_kind='main' THEN session_key END),
                               SUM(n*(kind='prompt')),SUM(n*(kind='response')),
                               SUM(CASE WHEN kind='response' THEN COALESCE(input,0)+COALESCE(cache_read,0)+COALESCE(cache_write,0)+COALESCE(output,0) END)
                           FROM {ROLLUP} WHERE {range_sql('day', windows, today)} AND {clause} GROUP BY 1""",
                   params, ("sessions", "prompts", "responses", "tokens"))
    last = min(windows[-1][1], today)
    # A period whose responses all lack a published rate has no estimate, not $0.
    for index, micros in bucket_costs(db, base, windows[0][0], last, case).items():
        rows.setdefault(index, {})["cost"] = micros
    for values in rows.values():
        values["tokens"] = values.get("tokens") or 0
    return trend_entries(windows, rows, {"sessions": 0, "prompts": 0, "responses": 0, "tokens": 0, "cost": 0}, earliest)


# ============================================================
# Breakdowns
# ============================================================

def coverage(db):
    # Asked one by one, each end of an agent's days is a single look into the index instead of a scan of every record.
    ends = "SELECT (SELECT MIN(day) FROM ai_records WHERE provider=?1),(SELECT MAX(day) FROM ai_records WHERE provider=?1)"
    result = {}
    for provider in PROVIDERS:
        first, last = db.execute(ends, (provider,)).fetchone()
        result[provider] = {"first_day": first, "last_day": last, **({"provider": provider} if first else {})}
    return result


def known_before(first_day, prior):
    """Whether an agent was already recorded when the earlier window began; otherwise its change means nothing."""
    return prior is not None and first_day is not None and first_day <= str(prior[0])


def agents(db, request, start, end, prior, whole):
    """Each agent's totals and change, the most used first."""
    result = []
    for provider, days in coverage(db).items():
        base = scope(db, dict(request, provider=provider))
        current = totals(db, base, start, end)
        previous = totals(db, base, *prior) if known_before(days["first_day"], prior) else None
        result.append({"id": provider, **current, "deltas": comparisons(current, previous, whole)})
    return sorted(result, key=lambda agent: -agent["tokens"]["total"])


def agent_tracks(db, request, period, today, now_hour):
    """Each agent's own chart values and the ones before, on the same buckets, to read them side by side."""
    kind, start, end, before, before_end = period
    tracks = {}
    for provider, days in coverage(db).items():
        base = scope(db, dict(request, provider=provider))
        values = chart(db, base, start, end, kind, today, days["first_day"], now_hour)
        ghost = chart(db, base, before, before_end, kind, today, days["first_day"], now_hour) if before else []
        tracks[provider] = {name: {"values": [point[name] for point in values],
                                   "ghost": aligned([point[name] for point in ghost], len(values))} for name in CHART_VALUES if name != "cost"}
    return tracks


def models(db, base, start, end, prior, whole):
    clause, params = where(base, start, end)
    previous = {}
    if prior:
        prior_clause, prior_params = where(base, *prior)
        previous = {(row["provider"], row["model"]): row["tokens"] for row in db.execute(
            f"""SELECT provider,model,SUM(COALESCE(input,0)+COALESCE(cache_read,0)+COALESCE(cache_write,0)+COALESCE(output,0)) AS tokens
                FROM {ROLLUP} WHERE kind='response' AND {prior_clause} GROUP BY provider,model""", prior_params)}
    priced = {}
    for group in _cost_groups(db, base, start, end):
        priced.setdefault((group["provider"], group["model"]), []).append(dict(group))
    first_days = {provider: days["first_day"] for provider, days in coverage(db).items()}
    result = []
    for row in db.execute(f"""SELECT provider,model,SUM(n) AS responses,SUM(n*derived) AS responses_derived,{_token_sums()}
                              FROM {ROLLUP} WHERE kind='response' AND {clause}
                              GROUP BY provider,model""", params):
        direct, derived = _tokens(row, "direct"), _tokens(row, "derived")
        tokens = _combined(direct, derived)
        before = previous.get((row["provider"], row["model"])) if prior else None
        estimate = ai_pricing.estimate(priced.get((row["provider"], row["model"]), []))
        result.append({"provider": row["provider"], "model": row["model"], "responses": row["responses"],
                       "responses_derived": row["responses_derived"], "tokens": tokens, "tokens_derived": derived,
                       "cost": {key: estimate[key] for key in ("low_micros", "high_micros", "complete")},
                       "delta_tokens": marked(delta(tokens["total"], before or 0), whole) if known_before(first_days[row["provider"]], prior) else None})
    result.sort(key=lambda item: (-item["tokens"]["total"], item["model"]))
    return result


def status(db):
    """Import coverage and skipped or excluded input, as counts only."""
    files = {}
    diagnostics = {provider: {} for provider in PROVIDERS}
    for row in db.execute("SELECT provider,state,diagnostics FROM ai_files"):
        counts = files.setdefault(row["provider"], {})
        counts[row["state"]] = counts.get(row["state"], 0) + 1
        for key, value in json.loads(row["diagnostics"]).items():
            if key == "reason":
                key = "excluded:" + value
                value = 1
            target = diagnostics[row["provider"]]
            target[key] = target.get(key, 0) + value
    meta = metadata(db)
    records = {row["provider"]: dict(row) for row in db.execute(
        "SELECT provider,COUNT(*) AS records,SUM(derived) AS derived FROM ai_records GROUP BY provider")}
    return {"last_import": meta.get("ai_last_import", ""),
            "providers": [{"id": provider, "files": files.get(provider, {}), "diagnostics": diagnostics[provider],
                           "records": records.get(provider, {}).get("records", 0),
                           "derived": records.get(provider, {}).get("derived", 0) or 0,
                           **coverage(db)[provider]} for provider in PROVIDERS]}


# ============================================================
# Query entry point
# ============================================================

def query(db, request):
    # Totals, charts and rows must see the same committed import.
    with db:
        db.execute("BEGIN")
        return build(db, request)


def build(db, request):
    view = request.get("view", "overview")
    if view not in VIEWS:
        raise ValueError("Unknown AI Activity view")
    result = {"view": view, "request_token": request.get("request_token")}
    if view == "status":
        return result | status(db)
    today = parse_date(request.get("today", dt.date.today().isoformat()))
    recorded = db.execute("SELECT MIN(day) FROM ai_records").fetchone()[0]
    period = periods(request, today, recorded)
    kind, start, end, _, _ = period
    finish = min(end, today)
    # One agent's chart starts with its own first log; days before it are gaps.
    earliest, complete = recorded_since(db, request.get("provider", ""), start, finish)
    # The page sends the hour as `hour`; `now_hour` is the shared name.
    now_hour = current_hour({"now_hour": request.get("now_hour", request.get("hour"))}, today)
    basis = comparison_basis(*period, today, now_hour, hourly=True, recorded_from=complete, first_record=earliest,
                             whole=whole_before(request))
    # A previous window that ends before any imported history has no comparison.
    prior = ((basis.start, basis.end, hour_cut(basis, "day"))
             if basis.start and earliest and str(basis.end) >= earliest else None)
    # Everything the report may look back to: the period before, the fair comparison and the trend.
    reach = [day for day in (start, period[3], basis.start, *(window[0] for window in trend_windows(kind, start))) if day]
    roll_up(db, min(reach), finish)
    base = scope(db, request)
    current = totals(db, base, start, finish)
    previous = totals(db, base, *prior) if prior else None
    result.update(period={"kind": kind, "start": str(start), "end": str(end)}, current=current,
                  deltas=comparisons(current, previous, basis.whole), comparison_basis=basis.payload(), has_history=recorded is not None,
                  coverage=coverage(db), filters={key: request.get(key, "") for key in ("provider", "account", "model")})
    if view in ("overview", "model"):
        current["cost"] = cost(db, base, start, finish)
        result["deltas"]["cost"] = marked(cost_delta(current["cost"], cost(db, base, *prior) if prior else None), basis.whole)
    if view in ("overview", "agents", "model"):
        result["trend"] = period_trend(db, base, kind, start, today, earliest)
    if view == "model":
        result["rates"] = ai_pricing.rate_card(request.get("provider", ""), request.get("model", ""))
    if view in ("overview", "agents", "model"):
        priced = view in ("overview", "model")
        result["chart"] = chart(db, base, start, end, kind, today, earliest, now_hour, priced=priced)
        result.update(chart_patterns(db, base, period, today, earliest, now_hour, len(result["chart"]), priced))
    if view in ("overview", "agents"):
        result["agents"] = agents(db, request, start, finish, prior, basis.whole)
    if view in ("overview", "models"):
        result["models"] = models(db, base, start, finish, prior, basis.whole)
    if view == "agents":
        result.update(status=status(db), tracks=agent_tracks(db, request, period, today, now_hour))
    return result


# ============================================================
# Accounts with usage
# ============================================================

EVER = ("0001-01-01", "9999-12-31")


def _usage(db, base, start, end):
    """Responses, tokens and estimated API cost of one account's attributed days within a window."""
    counted = totals(db, base, start, end)
    return {"responses": counted["responses"], "tokens": counted["tokens"]["total"], "cost": cost(db, base, start, end)}


def accounts(db, request):
    """The account listing plus what each account and each bill covered, so pages show value beside price."""
    result = manage_accounts(db, request)
    roll_up(db, *EVER)
    first_days = {provider: days["first_day"] for provider, days in coverage(db).items()}
    for account in result["accounts"]:
        base = account_clause(db, account["id"])
        account["usage"] = _usage(db, base, *EVER)
        # A bill that ended before any log of its agents paid for use nobody recorded: unknown, not worthless.
        since = min((first_days[period["provider"]] for period in account["periods"] if first_days[period["provider"]]), default=None)
        account["recorded_since"] = since
        for bill in account["bills"]:
            bill["usage"] = _usage(db, base, bill["start"], bill["end"] or EVER[1]) if since and bill["end"] >= since else None
    return result

