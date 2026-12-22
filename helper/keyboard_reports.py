"""Report keyboard activity by period and physical/group identity using indexed hourly aggregates, paced to the same hour of the previous period; depends on pacing.py and patterns.py."""

from device_presence import observations_available, status_for
from device_store import opaque
from pacing import bucket_sql, comparison_basis, current_hour, grouped, hour_cut, marked, range_sql, trend_entries, trend_windows, whole_before
from patterns import aligned, bucket_keys, bucket_sql as chart_bucket, calendar, recorded_days, resolution, rhythm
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
    """Chart points for the whole period; a bucket without coverage is null, a measured zero stays zero."""
    values = current.pop("trend")
    unit = resolution(kind, start, end)
    return [{"label": f"{key:02d}:00" if unit == "hour" else key, "value": values.get(key)}
            for key, _, _ in bucket_keys(unit, start, end)]


def bucket_values(points):
    return [point["value"] for point in points]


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
    basis = comparison_basis(kind, start, end, before, before_end, today, current_hour(request, today), hourly=True, recorded_from=earliest,
                             whole=whole_before(request))
    trend = chart_bucket(resolution(kind, start, end))
    current = summarize(db, start, end, selected, tables, trend)
    prior_selection = (selected[0] + hour_cut(basis), selected[1])
    previous = summarize(db, basis.start, basis.end, prior_selection, tables) if basis.start else None
    delta = None
    if current["observed_days"] and previous and previous["observed_days"]:
        difference = current["total"] - previous["total"]
        delta = marked({"value": difference,
                        "percent": difference / previous["total"] * 100 if previous["total"] else None}, basis.whole)
    first_recorded = db.execute("SELECT MIN(date) FROM keyboard_hours WHERE 1" + selected[0], selected[1]).fetchone()[0]
    points = timeline(current, start, end, kind)
    span = recorded_days(start, end, today, earliest)
    _, counters, column = tables
    return {"current": current, "previous": previous, "delta": delta, "comparison_basis": basis.payload(),
            "trend": period_trend(db, kind, start, today, selected, first_recorded),
            "device": device, "keyboard_metric": metric, "timeline": points,
            "ghost": aligned(bucket_values(timeline(summarize(db, before, before_end, selected, tables, trend),
                                                    before, before_end, kind)), len(points)) if before else [],
            "rhythm": rhythm(db, counters, f"SUM({column})", "1" + selected[0], selected[1], span) if kind != "day" else None,
            "calendar": calendar(db.execute(f"SELECT date,SUM({column}) FROM {counters} WHERE date BETWEEN ? AND ?" + selected[0]
                                            + " GROUP BY date", (str(start), str(end), *selected[1])), start, end) if kind == "year" else None,
            "devices": saved_keyboards(db, request.get("session")) if registered_only else device_catalog(db, excluded),
            "request_token": request.get("request_token")}
