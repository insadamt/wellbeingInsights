"""Report keyboard activity by period and physical/group identity using indexed hourly aggregates, paced to the same hour of the previous period; depends on pacing.py."""

import datetime as dt

from device_presence import observations_available, status_for
from device_store import opaque
from pacing import bucket_sql, comparison_basis, current_hour, grouped, hour_cut, range_sql, trend_entries, trend_windows
from periods import periods
from store import parse_date


def saved_keyboards(db, session=None):
    available = observations_available(db, session)
    devices = {}
    for row in db.execute("""SELECT e.id,e.name,m.present,m.legacy FROM device_entities e
        JOIN device_hardware m ON m.device=e.id WHERE e.kind='keyboard'
        ORDER BY e.name COLLATE NOCASE,e.id"""):
        status = status_for(row["present"], row["legacy"], available)
        device = devices.setdefault(row["id"], {"id": "device:" + row["id"], "name": row["name"],
                                                "group": None, "status": status})
        if status == "connected" or (device["status"] == "disconnected" and status == "unavailable"):
            device["status"] = status
    return list(devices.values())


def device_catalog(db, excluded):
    devices = []
    groups = {}
    for row in db.execute("""SELECT keyboard_sources.id,
       CASE WHEN lower(keyboard_sources.name) IN ('at translated set 2 keyboard', 'built-in keyboard')
                 AND lower(alias) IN ('', 'at translated set 2 keyboard')
            THEN 'Built-in Keyboard' ELSE COALESCE(NULLIF(alias,''),keyboard_sources.name)
       END label, group_id, keyboard_groups.name group_name
       FROM keyboard_sources LEFT JOIN keyboard_groups ON group_id=keyboard_groups.id
       ORDER BY label COLLATE NOCASE,keyboard_sources.id"""):
        if row["id"] in excluded or db.execute("SELECT 1 FROM device_history h JOIN device_hardware m ON m.id=h.hardware WHERE h.scope='keyboard' AND h.source=? AND m.device IS NOT NULL", (row["id"],)).fetchone():
            continue
        source = {"id": row["id"], "name": row["label"], "group": row["group_id"]}
        devices.append(source)
        if row["group_id"] is not None:
            key = "group:" + str(row["group_id"])
            group = groups.setdefault(key, {"id": key, "name": row["group_name"], "members": []})
            group["members"].append(source["id"])
    return saved_keyboards(db) + list(groups.values()) + devices


def source_filter(device):
    if device.startswith("device:"):
        return " AND source IN (SELECT source_key FROM keyboard_sources JOIN device_history h ON h.scope='keyboard' AND keyboard_sources.id=h.source JOIN device_hardware m ON m.id=h.hardware WHERE m.device=?)", (opaque(device[7:]),)
    if not device:
        return "", ()
    if device.startswith("group:"):
        return " AND source IN (SELECT source_key FROM keyboard_sources WHERE group_id=?)", (int(device[6:]),)
    return " AND source=(SELECT source_key FROM keyboard_sources WHERE id=?)", (opaque(device),)


def summarize(db, start, end, selected, tables, trend=None):
    hours, counters, column = tables
    where = " WHERE date BETWEEN ? AND ?" + selected[0]
    args = (str(start), str(end), *selected[1])
    observed = db.execute(f"SELECT COUNT(DISTINCT date) FROM {hours}" + where, args).fetchone()[0]
    counts = (dict(db.execute(f"SELECT code,SUM({column}) FROM {counters}" + where + " GROUP BY code", args))
              if trend is not None else None)
    total = (sum(counts.values()) if counts is not None else
             db.execute(f"SELECT COALESCE(SUM({column}),0) FROM {counters}" + where, args).fetchone()[0])
    summary = {"start": str(start), "end": str(end), "observed_days": observed,
               "total": total if observed else None, "average": total / observed if observed else None}
    if trend is None:
        return summary
    summary["counts"] = counts
    # The coverage query preserves measured zero separately from gaps in the timeline.
    summary["trend"] = {key: 0 for key, in db.execute("SELECT DISTINCT " + trend + f" FROM {hours}" + where, args)}
    summary["trend"].update(db.execute("SELECT " + trend + f",SUM({column}) FROM {counters}" + where + " GROUP BY 1", args))
    return summary


def timeline(current, start, end, kind):
    values = current.pop("trend")
    if kind == "day":
        return [{"label": f"{hour:02d}:00", "value": values.get(hour)} for hour in range(24)]
    if (end - start).days > 366:
        if (end.year - start.year) > 30:
            return [{"label": str(year), "value": values.get(str(year))} for year in range(start.year, end.year + 1)]
        year, month = start.year, start.month
        result = []
        while (year, month) <= (end.year, end.month):
            key = f"{year:04d}-{month:02d}"
            result.append({"label": key, "value": values.get(key)})
            year, month = (year + 1, 1) if month == 12 else (year, month + 1)
        return result
    return [{"label": key, "value": values.get(key)}
            for offset in range((end - start).days + 1)
            for key in [str(start + dt.timedelta(days=offset))]]


TREND_TABLES = {"presses": ("keyboard_counts", "presses"), "repeats": ("keyboard_repeats", "repeats"),
                "holds": ("keyboard_holds", "holds")}


def period_trend(db, kind, start, today, selected, earliest):
    """Full key, repeat and hold totals of the seven periods ending with the selected one, for the same devices."""
    windows = trend_windows(kind, start)
    if not windows:
        return []
    case, dates = bucket_sql("date", windows), range_sql("date", windows, today)
    rows = {}
    for key, (table, column) in TREND_TABLES.items():
        for index, values in grouped(db, f"SELECT {case},SUM({column}) FROM {table} WHERE {dates}" + selected[0]
                                     + " GROUP BY 1", selected[1], (key,)).items():
            rows.setdefault(index, {}).update(values)
    return trend_entries(windows, rows, dict.fromkeys(TREND_TABLES, 0), earliest)


def query(db, request):
    device = request.get("device", "")
    excluded = {opaque(source) for source in request.get("excluded_devices", [])}
    predicate, arguments = source_filter(device)
    registered_only = request.get("registered_only") is True
    if registered_only:
        predicate += """ AND source IN (SELECT k.source_key FROM keyboard_sources k
            JOIN device_history h ON h.scope='keyboard' AND h.source=k.id
            JOIN device_hardware m ON m.id=h.hardware
            JOIN device_entities e ON e.id=m.device WHERE e.kind='keyboard')"""
    if excluded:
        placeholders = ",".join("?" for _ in excluded)
        predicate += f" AND source NOT IN (SELECT source_key FROM keyboard_sources WHERE id IN ({placeholders}))"
        arguments += tuple(excluded)
    selected = predicate, arguments
    metric = request.get("keyboard_metric", "presses")
    if metric == "presses":
        tables = ("keyboard_hours", "keyboard_counts", "presses")
    elif metric == "repeats":
        tables = ("keyboard_repeat_hours", "keyboard_repeats", "repeats")
    elif metric == "holds":
        tables = ("keyboard_hold_hours", "keyboard_holds", "holds")
    else:
        raise ValueError("Invalid keyboard metric")
    earliest = db.execute(f"SELECT MIN(date) FROM {tables[0]} WHERE 1" + selected[0], selected[1]).fetchone()[0]
    today = parse_date(request["today"])
    kind, start, end, before, before_end = periods(request, today, earliest)
    basis = comparison_basis(kind, start, end, before, before_end, today, current_hour(request, today), hourly=True)
    trend = "hour" if kind == "day" else "date"
    if (end - start).days > 366:
        trend = "substr(date,1,4)" if (end.year - start.year) > 30 else "substr(date,1,7)"
    current = summarize(db, start, end, selected, tables, trend)
    prior_selection = (selected[0] + hour_cut(basis), selected[1])
    previous = summarize(db, basis.start, basis.end, prior_selection, tables) if basis.start else None
    delta = None
    if current["observed_days"] and previous and previous["observed_days"]:
        difference = current["total"] - previous["total"]
        delta = {"value": difference,
                 "percent": difference / previous["total"] * 100 if previous["total"] else None}
    first_recorded = db.execute("SELECT MIN(date) FROM keyboard_hours WHERE 1" + selected[0], selected[1]).fetchone()[0]
    return {"current": current, "previous": previous, "delta": delta, "comparison_basis": basis.payload(),
            "trend": period_trend(db, kind, start, today, selected, first_recorded),
            "device": device, "keyboard_metric": metric,
            "timeline": timeline(current, start, end, kind), "devices": saved_keyboards(db, request.get("session")) if registered_only else device_catalog(db, excluded),
            "request_token": request.get("request_token")}
