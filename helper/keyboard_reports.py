"""Report keyboard activity by period and physical/group identity using indexed hourly aggregates."""

import datetime as dt

from keyboard_store import opaque
from periods import periods
from store import parse_date


def device_catalog(db):
    devices = []
    groups = {}
    for row in db.execute("""SELECT keyboard_sources.id,
       COALESCE(NULLIF(alias,''),keyboard_sources.name) label, group_id, keyboard_groups.name group_name
       FROM keyboard_sources LEFT JOIN keyboard_groups ON group_id=keyboard_groups.id
       ORDER BY label COLLATE NOCASE,keyboard_sources.id"""):
        source = {"id": row["id"], "name": row["label"], "group": row["group_id"]}
        devices.append(source)
        if row["group_id"] is not None:
            key = "group:" + str(row["group_id"])
            group = groups.setdefault(key, {"id": key, "name": row["group_name"], "members": []})
            group["members"].append(source["id"])
    return list(groups.values()) + devices


def source_filter(device):
    if not device:
        return "", ()
    if device.startswith("group:"):
        return " AND source IN (SELECT source_key FROM keyboard_sources WHERE group_id=?)", (int(device[6:]),)
    return " AND source=(SELECT source_key FROM keyboard_sources WHERE id=?)", (opaque(device),)


def summarize(db, start, end, selected, trend=None):
    where = " WHERE date BETWEEN ? AND ?" + selected[0]
    args = (str(start), str(end), *selected[1])
    observed = db.execute("SELECT COUNT(DISTINCT date) FROM keyboard_hours" + where, args).fetchone()[0]
    counts = (dict(db.execute("SELECT code,SUM(presses) FROM keyboard_counts" + where + " GROUP BY code", args))
              if trend is not None else None)
    total = (sum(counts.values()) if counts is not None else
             db.execute("SELECT COALESCE(SUM(presses),0) FROM keyboard_counts" + where, args).fetchone()[0])
    summary = {"start": str(start), "end": str(end), "observed_days": observed,
               "total": total if observed else None, "average": total / observed if observed else None}
    if trend is None:
        return summary
    summary["counts"] = counts
    # The coverage query preserves measured zero separately from gaps in the timeline.
    summary["trend"] = {key: 0 for key, in db.execute("SELECT DISTINCT " + trend + " FROM keyboard_hours" + where, args)}
    summary["trend"].update(db.execute("SELECT " + trend + ",SUM(presses) FROM keyboard_counts" + where + " GROUP BY 1", args))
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


def query(db, request):
    device = request.get("device", "")
    selected = source_filter(device)
    earliest = db.execute("SELECT MIN(date) FROM keyboard_hours WHERE 1" + selected[0], selected[1]).fetchone()[0]
    today = parse_date(request["today"])
    kind, start, end, before, before_end = periods(request, today, earliest)
    trend = "hour" if kind == "day" else "date"
    if (end - start).days > 366:
        trend = "substr(date,1,4)" if (end.year - start.year) > 30 else "substr(date,1,7)"
    current = summarize(db, start, end, selected, trend)
    previous = summarize(db, before, before_end, selected) if before else None
    delta = None
    if current["observed_days"] and previous and previous["observed_days"]:
        difference = current["total"] - previous["total"]
        delta = {"value": difference,
                 "percent": difference / previous["total"] * 100 if previous["total"] else None}
    return {"current": current, "previous": previous, "delta": delta, "device": device,
            "timeline": timeline(current, start, end, kind), "devices": device_catalog(db),
            "request_token": request.get("request_token")}
