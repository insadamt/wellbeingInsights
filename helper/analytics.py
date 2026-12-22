"""Period reports and paged canonical-app statistics, paced against the same elapsed days of the previous period.

Why: the wellbeing source keeps daily totals only, so the hourly view of a day and the weekday
rhythm come from screen focus time, which follows the daily total closely but is measured
separately; the UI says so. Depends on indexed aggregates, snapshots, pacing, patterns and the
permanent catalog.
"""
import datetime as dt

from activity import SCREEN_TIME, metric_for
from aggregates import direct as daily_aggregate
from catalog import app_info, resolve_id, selected_identities, membership_signature
from pacing import bucket_sql, comparison_basis, current_hour, grouped, marked, range_sql, trend_entries, trend_windows, whole_before
from patterns import HOURS, aligned, bucket_keys, calendar, recorded_days, resolution, rhythm
from periods import DAY, periods
from snapshots import aggregate, totals_sql
from running_total import current_minute, running_totals, total_at
from store import day_counters, metadata, parse_date
from app_search import search_filter, source_search_fields


def delta(current, previous, available):
    if not available:
        return {"seconds": None, "percent": None}
    difference = current - previous
    return {"seconds": difference, "percent": difference / previous * 100 if previous else None}


def context(db, payload):
    today = parse_date(payload.get("today", str(dt.date.today())))
    first_day = payload.get("first_day", 1)
    if type(first_day) is not int or not 0 <= first_day <= 6:
        raise ValueError("first_day must use Sunday=0 through Saturday=6")
    metric = metric_for(payload)
    coverage = "days WHERE observed=1" if metric == SCREEN_TIME else "activity_days"
    earliest = db.execute(f"SELECT MIN(date) FROM {coverage}").fetchone()[0]
    period = periods(payload, today, min(earliest, str(today)) if earliest else earliest)
    # Wellbeing keeps daily totals only, so pacing can cut whole days but never the current hour.
    basis = comparison_basis(*period, today, current_hour(payload, today), hourly=False, recorded_from=earliest,
                             whole=whole_before(payload))
    return today, first_day, period, basis, earliest


def prior_kind(kind, basis):
    """A cut window is no calendar period, so it must not read or create a completed-period snapshot."""
    return "custom" if basis.cut else kind


def trend(db, kind, start, today, metric, earliest):
    """Full totals of the selected metric for the seven periods ending with the selected one, in one grouped query."""
    windows = trend_windows(kind, start)
    if not windows:
        return []
    case, dates = bucket_sql("date", windows), range_sql("date", windows, today)
    column, table = ("active", "days") if metric == SCREEN_TIME else (metric, "activity_days")
    # App usage is left out: summing daily_apps over seven years would bypass the snapshot cache.
    rows = grouped(db, f"SELECT {case},SUM({column}) FROM {table} WHERE {dates} GROUP BY 1", (), ("total",))
    return trend_entries(windows, rows, {"total": 0}, earliest)


# ============================================================
# When: previous period, hours, rhythm and calendar
# ============================================================

FOCUS = "SUM(focused_ms)/1000.0"
RECENT_DAYS = 30


def focus_hours(db, day):
    """Seconds of screen focus per hour of one day; null where the screens were not observed."""
    values = dict(tuple(row) for row in db.execute(f"SELECT hour,{FOCUS} FROM screen_hours WHERE date=? GROUP BY hour", (str(day),)))
    return [values.get(hour) for hour in range(HOURS)]


def patterns(db, period, today, first_day, metric, identity, source_id, force_direct):
    """Chart companions of a report. Hourly and calendar views describe the whole device, so apps get their recent days instead."""
    kind, start, end, before, before_end = period
    result = {"ghost": []}
    if before:
        monthly = resolution(kind, start, end) == "month"
        # A completed period comes from its snapshot; only a single merged source has to be read directly.
        ghost = (daily_aggregate(db, before, before_end, today, identity, monthly, source_id, metric) if source_id
                 else aggregate(db, before, before_end, today, identity, kind, first_day, force_direct, metric))["chart"]
        result["ghost"] = aligned([bucket["seconds"] if bucket["observed_days"] else None for bucket in ghost],
                                  len(bucket_keys("month" if monthly else "date", start, end)))
    if identity is not None:
        if kind == "day":
            first = end - DAY * (RECENT_DAYS - 1)
            result["recent"] = daily_aggregate(db, first, end, today, identity, False, source_id, metric)["chart"]
        return result
    if metric == SCREEN_TIME:
        if kind == "day":
            result.update(hours=focus_hours(db, start), hours_ghost=focus_hours(db, before))
        else:
            first = db.execute("SELECT MIN(date) FROM screen_hours").fetchone()[0]
            result["rhythm"] = rhythm(db, "screen_hours", FOCUS, "1", (), recorded_days(start, end, today, first))
    if kind == "year":
        column, table = ("active", "days WHERE observed=1 AND") if metric == SCREEN_TIME else (metric, "activity_days WHERE")
        result["calendar"] = calendar(db.execute(f"SELECT date,{column} FROM {table} date BETWEEN ? AND ?", (str(start), str(end))), start, end)
    return result


def app_rank(db, period, today, first_day, metric, seconds, force_direct):
    """(position, apps used) of an app by its total in the period, or None when it was not used."""
    kind, start, end, _, _ = period
    if not seconds:
        return None
    sql, args = totals_sql(db, kind, start, end, today, first_day, force_direct, metric)
    ahead, used = db.execute(f"SELECT SUM(seconds>?),SUM(seconds>0) FROM ({sql})", (seconds, *args)).fetchone()
    return {"position": (ahead or 0) + 1, "of": used or 0}


# ============================================================
# Reports
# ============================================================

def app_page(db, payload, available=None, total=None, observed=None):
    today, first_day, (kind, start, end, _, _), basis, _ = context(db, payload)
    direct = payload.get("_direct", False)
    metric = metric_for(payload)
    current, args = totals_sql(db, kind, start, end, today, first_day, direct, metric)
    previous, prior_args = totals_sql(db, prior_kind(kind, basis), basis.start, basis.end, today, first_day, direct, metric)
    prefix = f"WITH current AS ({current}),previous AS ({previous}),ids AS (SELECT app_id FROM current UNION SELECT app_id FROM previous) "
    selection = "FROM ids JOIN identities i ON i.id=ids.app_id LEFT JOIN current c ON c.app_id=ids.app_id LEFT JOIN previous p ON p.app_id=ids.app_id WHERE 1"
    selection += search_filter(db, payload.get("search", ""))
    if payload.get("current_only"):
        selection += " AND COALESCE(c.seconds,0)>0"
    args = [*args, *prior_args]
    count = db.execute(prefix + "SELECT COUNT(*) " + selection, args).fetchone()[0]
    limit = max(1, min(50, int(payload.get("limit", 50))))
    offset = max(0, int(payload.get("offset", 0)))
    if available is None or total is None or observed is None:
        report = query(db, {**payload, "_omit_apps": True})
        available, total = report["comparison"]["available"], report["current"]["total"]
        observed = report["current"]["observed_days"] > 0
    sort = payload.get("sort", "most")
    ordering = {"most": "seconds DESC,ids.app_id", "least": "seconds ASC,ids.app_id",
                "name": "i.name COLLATE NOCASE,ids.app_id"}.get(sort)
    if ordering is None:
        raise ValueError("Invalid app sort order")
    rows = db.execute(prefix + "SELECT ids.app_id,COALESCE(c.seconds,0) seconds,COALESCE(p.seconds,0) prior " + selection + " ORDER BY " + ordering + " LIMIT ? OFFSET ?", [*args, limit, offset])
    apps = []
    for row in rows:
        apps.append({**app_info(db, row["app_id"]), "seconds": row["seconds"], "observed": observed or metric == SCREEN_TIME,
                     "share": row["seconds"] / total * 100 if total else 0,
                     "delta": marked(delta(row["seconds"], row["prior"], available), basis.whole)})
    return {"apps": apps, "total": count, "offset": offset, "comparison_basis": basis.payload(),
            "request_token": payload.get("request_token")}


def query(db, payload, app_id=None):
    today, first_day, period, basis, earliest = context(db, payload)
    kind, start, end, _, _ = period
    prior_start, prior_end, before = basis.start, basis.end, prior_kind(kind, basis)
    identity = resolve_id(db, app_id) if app_id is not None else None
    direct = payload.get("_direct", False)
    metric = metric_for(payload)
    source_id = payload.get("source_id") or None
    if source_id is not None:
        if identity is None or not isinstance(source_id, str) or not db.execute("SELECT 1 FROM sources WHERE identity_id=? AND raw_id=?", (identity, source_id)).fetchone():
            raise ValueError("App is not a member of this group")
        monthly = kind == "year" or kind in ("all", "custom") and (end - start).days + 1 > 92
        from aggregates import direct as source_aggregate
        current = source_aggregate(db, start, end, today, identity, monthly, source_id, metric)
        previous_monthly = before == "year" or before in ("all", "custom") and prior_start is not None and (prior_end - prior_start).days + 1 > 92
        previous = source_aggregate(db, prior_start, prior_end, today, identity, previous_monthly, source_id, metric) if prior_start else None
    else:
        current = aggregate(db, start, end, today, identity, kind, first_day, direct, metric)
        previous = aggregate(db, prior_start, prior_end, today, identity, before, first_day, direct, metric)
    available = bool(current["observed_days"] and previous and previous["observed_days"])
    reason = ("all_time" if previous is None else "no_current_records" if not current["observed_days"]
              else "no_previous_records" if not previous["observed_days"]
              else "zero_baseline" if previous["total"] == 0 else "recorded_totals")
    comparison = {"available": available, "reason": reason,
                  "current_observed_days": current["observed_days"], "current_calendar_days": current["calendar_days"],
                  "previous_observed_days": previous["observed_days"] if previous else 0,
                  "previous_calendar_days": previous["calendar_days"] if previous else 0}
    if app_id is None and metric == SCREEN_TIME:
        for value, period_kind, period_start, period_end in ((current, kind, start, end), (previous, before, prior_start, prior_end)):
            if value is not None:
                sql, args = totals_sql(db, period_kind, period_start, period_end, today, first_day, direct, metric)
                value["app_usage"] = db.execute("SELECT COALESCE(SUM(seconds),0) FROM (" + sql + ")", args).fetchone()[0]
    chart = current.pop("chart")
    if previous:
        previous.pop("chart")
    paced = app_id is None and metric == SCREEN_TIME and basis.mode == "full_partial" and available
    by_now = total_at(db, basis.start, current_minute(payload, today)) if paced else None
    if by_now is not None:
        # The running total was noted yesterday, so today meets the same stretch of it. App use has no such record.
        basis, previous["total"] = basis._replace(mode="elapsed"), by_now
    result = {"period": kind, "metric": metric, "current": current, "previous": previous, "comparison": comparison,
              "comparison_basis": basis.payload(),
              "total_delta": marked(delta(current["total"], previous["total"] if previous else 0, available), basis.whole),
              "average_delta": delta(current["average"], previous["average"] if previous else 0, available),
              "apps": [], "apps_total": 0, "chart": chart,
              "monthly": kind == "year" or kind in ("all", "custom") and (end - start).days + 1 > 92,
              "last_sync": metadata(db).get("last_sync"), "request_token": payload.get("request_token")}
    if app_id is None and metric == SCREEN_TIME:
        result["app_usage_delta"] = marked(delta(current["app_usage"], previous["app_usage"] if previous else 0, available and by_now is None), basis.whole)
    if app_id is None and not payload.get("_omit_apps"):
        page = app_page(db, payload, available, current["total"], current["observed_days"] > 0)
        result.update(apps=page["apps"], apps_total=page["total"], trend=trend(db, kind, start, today, metric, earliest))
    if not payload.get("_omit_apps"):
        result.update(patterns(db, period, today, first_day, metric, identity, source_id, direct))
    if identity is not None and source_id is None:
        result["rank"] = app_rank(db, period, today, first_day, metric, current["total"], direct)
    if metric == SCREEN_TIME and payload.get("live_basis") and app_id is None and start == end == today:
        result["live_basis"] = today_basis(db, str(today), basis.whole)
    return result


def today_basis(db, date, whole=False):
    """One cached baseline for live Today; no Python reads per DMS notification. Set against all of yesterday, it has no pace."""
    yesterday = (parse_date(date) - DAY).isoformat()
    prev = db.execute("SELECT s.identity_id, SUM(a.seconds) seconds FROM daily_apps a "
                      "JOIN sources s ON a.raw_id=s.raw_id WHERE a.date=? GROUP BY s.identity_id",
                      (yesterday,))
    previous_apps = dict(prev)
    aliases = dict(db.execute("SELECT raw_id, identity_id FROM sources"))
    identities = {}
    for key in set(aliases.values()) | set(previous_apps):
        info = app_info(db, key)
        identities[key] = {field: info[field] for field in ("id", "canonical_id", "name", "icon", "source_ids")}
        identities[key]["search_aliases"] = " ".join(" ".join(source_search_fields(source)) for source in info["sources"])
    return {"counters": day_counters(db, date), "previous_apps": previous_apps,
            "aliases": aliases, "identities": identities, "pace": [] if whole else running_totals(db, yesterday)}


def app_query(db, payload):
    app_id = payload.get("app_id")
    if not isinstance(app_id, str) or not app_id.strip() or len(app_id) > 4096:
        raise ValueError("A valid app_id is required")
    result = query(db, payload, app_id)
    result.pop("apps")
    result.update(app_id=app_id, app=app_info(db, app_id), source_id=payload.get("source_id") or "")
    return result


def merge_preview(db, payload):
    identities = selected_identities(db, payload)
    apps = [app_info(db, identity) for identity in identities]
    signature = membership_signature(db, identities)
    target = identities[0]
    placeholders = ",".join("?" for _ in identities)
    db.execute("SAVEPOINT merge_preview")
    try:
        # Preview uses a rolled-back mapping and direct reads; it cannot publish or poison saved snapshots.
        db.execute(f"UPDATE sources SET identity_id=? WHERE identity_id IN ({placeholders})", [target, *identities])
        selection = {**payload, "app_id": target, "_direct": True}
        result = {"apps": apps, "membership_signature": signature, "selected": app_query(db, selection),
                  "all_time": app_query(db, {**selection, "kind": "all"}),
                  "request_token": payload.get("request_token")}
    finally:
        db.execute("ROLLBACK TO merge_preview")
        db.execute("RELEASE merge_preview")
    return result
