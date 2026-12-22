"""Report screen durations, cursor metrics, usage distribution, and per-panel heatmaps, paced to the same hour of the previous period."""

import json

from device_presence import status_for
from device_store import opaque
from pacing import grouped, hour_cut
from peripheral_reports import bounds, bucket, comparison, patterns, series, trend, trend_scope, window
from screen_grid import COLUMNS, ROWS

DURATION_METRICS = {"connected": "connected_ms", "on": "on_ms", "focused": "focused_ms",
                    "active": "active_ms", "cursor": "cursor_ms"}
INTERACTIVE = "SUM(interactive_ms)>0 OR SUM(pixels+clicks+cursor_switches+focus_switches)>0"
METRICS = {metric: f"SUM({field})/1000.0" if metric in ("connected", "on")
           else f"CASE WHEN {INTERACTIVE} THEN SUM({field})/1000.0 END"
           for metric, field in DURATION_METRICS.items()}
METRICS.update({metric: f"CASE WHEN {INTERACTIVE} THEN SUM({metric}) END"
                for metric in ("pixels", "clicks", "cursor_switches", "focus_switches")})
METRICS["metres"] = f"CASE WHEN ({INTERACTIVE}) AND SUM(unknown_pixels)=0 AND SUM(dimensioned_ms+metres)>0 THEN SUM(metres) END"
SOURCE = """screen_hours p JOIN device_hardware h ON h.id=p.source"""


def screens(db, request):
    available = bool(db.execute("SELECT 1 FROM screen_receipt WHERE available=1 AND session=?",
                                (request.get("screen_session"),)).fetchone())
    rows = db.execute("""SELECT s.*,h.device,h.present,h.last_seen,COALESCE(e.name,h.name) label
        FROM screen_sources s JOIN device_hardware h USING(id) LEFT JOIN device_entities e ON e.id=h.device
        ORDER BY label COLLATE NOCASE,s.id""")
    return [{**json.loads(row["metadata"]), "device": row["device"] or row["id"],
             "label": row["label"], "last_seen": row["last_seen"],
             "status": status_for(row["present"], False, available)}
            for row in rows]


def summarize(db, predicate, args, start, end):
    fields = ",".join(f'{calculation} AS "{metric}"' for metric, calculation in METRICS.items())
    return dict(db.execute(f"SELECT {fields} FROM {SOURCE} WHERE {predicate} AND date BETWEEN ? AND ?",
                           (*args, str(start), str(end))).fetchone())


def period_trend(db, predicate, args, kind, start, request, earliest):
    """Full totals of every reported metric for the seven periods ending with the selected one."""
    scope = trend_scope(kind, start, request)
    if scope is None:
        return []
    windows, case, dates = scope
    rows = grouped(db, f"SELECT {case}," + ",".join(METRICS.values()) + f" FROM {SOURCE} WHERE {predicate} AND {dates} GROUP BY 1",
                   args, tuple(METRICS))
    return trend(windows, rows, METRICS, earliest)


def heatmap(db, identifier, start, end):
    values = db.execute("""SELECT cell,SUM(click),SUM(movement),SUM(presence) FROM screen_grid
                           WHERE source=? AND date BETWEEN ? AND ? GROUP BY cell""", (identifier, str(start), str(end)))
    grid = {key: [0] * (COLUMNS * ROWS) for key in ("click", "movement", "presence")}
    for index, click, movement, presence in values:
        for key, value in zip(grid, (click, movement, presence / 1000)):
            grid[key][index] = value
    return grid


def query(db, request):
    device = request.get("device", "")
    if device:
        predicate, args = "(h.device=? OR h.id=?)", (opaque(device), device)
    else:
        predicate, args = "1", ()
    metric = request.get("metric", "active")
    distribution = request.get("distribution", "active")
    if metric not in METRICS or distribution not in METRICS:
        raise ValueError("Unknown screen metric")
    kind, start, end, basis, earliest, prior = bounds(db, request, SOURCE, predicate, args)
    current = summarize(db, predicate, args, start, end)
    prior_predicate = predicate + hour_cut(basis, "p.date", "p.hour")
    previous = summarize(db, prior_predicate, args, basis.start, basis.end) if basis.start else None
    dates = (str(start), str(end))
    available = screens(db, request)
    visible = [item for item in available if not device or device in (item["id"], item["device"])]
    # Distribution reports each physical output, even when saved displays are merged.
    display_totals = dict(db.execute(f"""SELECT source,{METRICS[distribution]} FROM screen_hours
        WHERE date BETWEEN ? AND ? GROUP BY source""", dates))
    choices = {item["id"] for item in visible}
    heatmap_screen = request.get("heatmap_screen", "")
    if heatmap_screen not in choices:
        heatmap_screen = visible[0]["id"] if visible else ""
    grid = heatmap(db, heatmap_screen, start, end) if heatmap_screen else {}
    date_bucket = bucket(kind, start, end)
    values = db.execute(f"""SELECT {date_bucket},{METRICS[metric]} FROM {SOURCE}
        WHERE {predicate} AND date BETWEEN ? AND ? GROUP BY 1""", (*args, *dates))
    devices = {}
    for item in available:
        item_status = item["status"]
        saved = devices.setdefault(item["device"], {"id": item["device"], "name": item["label"], "status": item_status})
        if item_status == "connected" or (item_status == "unavailable" and saved["status"] == "disconnected"):
            saved["status"] = item_status
    return {"current": window(start, end), "metrics": current, "previous": previous,
            "delta": comparison(current, previous, basis.whole), "comparison_basis": basis.payload(),
            "trend": period_trend(db, predicate, args, kind, start, request, earliest),
            "timeline": series(values, start, end, kind),
            **patterns(db, SOURCE, METRICS[metric], predicate, args, (kind, start, end), prior, request["today"], earliest),
            "devices": list(devices.values()), "screens": visible, "heatmap_screen": heatmap_screen, "grid": grid,
            "distribution": [{"id": item["id"], "name": item["name"], "connector": item["connector"],
                              "value": display_totals.get(item["id"])} for item in available],
            "request_token": request.get("request_token")}
