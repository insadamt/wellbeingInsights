"""Report pointing activity for saved hardware, with DPI applied at the physical-source level, paced to the same hour of the previous period."""

from device_presence import catalog
from device_store import opaque
from pacing import grouped, hour_cut
from peripheral_reports import bounds, bucket, comparison, patterns, series, trend, trend_scope, window
from pointing_metrics import MOUSE_HARDWARE

DEFAULT_DPI = 800
SOURCES = """JOIN device_history h ON h.scope='pointing' AND h.source=p.source
    JOIN device_hardware hardware ON hardware.id=h.hardware
    JOIN device_entities e ON e.id=hardware.device
    JOIN pointing_sources source ON source.id=p.source
    LEFT JOIN pointing_dpi settings ON settings.hardware=hardware.id"""
DISTANCE = f"CASE WHEN distance_observed=1 THEN CASE source.kind WHEN 'mouse' THEN counts*0.0254/COALESCE(dpi,{DEFAULT_DPI}) ELSE contact_mm/1000.0 END END"
METRICS = {"clicks": "SUM(clicks)", "doubles": "SUM(doubles)", "counts": "SUM(CASE source.kind WHEN 'mouse' THEN CASE WHEN distance_observed=1 THEN counts END END)",
           "distance": f"SUM({DISTANCE})", "active": "SUM(active_ms)/1000.0",
           "scroll": "SUM(CASE WHEN vertical_observed=1 OR horizontal_observed=1 THEN up+down+leftward+rightward END)",
           "up": "SUM(CASE WHEN vertical_observed=1 THEN up END)", "down": "SUM(CASE WHEN vertical_observed=1 THEN down END)",
           "left": "SUM(CASE WHEN horizontal_observed=1 THEN leftward END)", "right": "SUM(CASE WHEN horizontal_observed=1 THEN rightward END)"}


def selection(request):
    predicate = ["e.kind IN ('mouse','touchpad')"]
    args = []
    if device := request.get("device"):
        predicate.append("e.id=?")
        args.append(opaque(device))
    if request.get("device_kind") in ("mouse", "touchpad"):
        predicate.append("e.kind=?")
        args.append(request["device_kind"])
    return " AND ".join(predicate), args


def summarize(db, predicate, args, start, end):
    selection = f" FROM pointing_hours p {SOURCES} WHERE {predicate} AND date BETWEEN ? AND ?"
    arguments = (*args, str(start), str(end))
    measurements = dict(db.execute("SELECT " + ",".join(f'{sql} AS "{key}"' for key, sql in METRICS.items())
                                   + selection, arguments).fetchone())
    clicks, active = measurements["clicks"], measurements["active"]
    measurements["click_rate"] = clicks * 60 / active if active else None
    if clicks is None:
        measurements.update({"sessions": None, "average_session": None, "longest_session": None})
    else:
        count, average, longest = db.execute(f"""SELECT COUNT(*),AVG(duration)/1000.0,MAX(duration)/1000.0 FROM (
            SELECT SUM(duration_ms) duration FROM pointing_sessions p {SOURCES}
            WHERE {predicate} AND date BETWEEN ? AND ? GROUP BY p.source,lease,session)""", arguments).fetchone()
        measurements.update({"sessions": count, "average_session": average, "longest_session": longest})
    return measurements


RATIOS = ("click_rate", "average_session", "longest_session")


def period_trend(db, predicate, args, kind, start, request, earliest):
    """Full totals of every reported metric for the seven periods ending with the selected one."""
    scope = trend_scope(kind, start, request)
    if scope is None:
        return []
    windows, case, dates = scope
    rows = grouped(db, f"SELECT {case}," + ",".join(METRICS.values()) + f" FROM pointing_hours p {SOURCES} "
                   f"WHERE {predicate} AND {dates} GROUP BY 1", args, tuple(METRICS))
    sessions = grouped(db, f"""SELECT bucket,COUNT(*),AVG(duration)/1000.0,MAX(duration)/1000.0 FROM (
        SELECT {case} bucket,SUM(duration_ms) duration FROM pointing_sessions p {SOURCES}
        WHERE {predicate} AND {dates} GROUP BY bucket,p.source,lease,session) GROUP BY bucket""",
        args, ("sessions", "average_session", "longest_session"))
    for index, values in rows.items():
        values["click_rate"] = values["clicks"] * 60 / values["active"] if values["active"] else None
        values.update(sessions.get(index, {}))
    return trend(windows, rows, (*METRICS, *RATIOS, "sessions"), earliest, RATIOS)


def query(db, request):
    predicate, args = selection(request)
    metric = request.get("metric", "clicks")
    if metric not in METRICS:
        raise ValueError("Invalid pointing metric")
    source = f"pointing_hours p {SOURCES}"
    kind, start, end, basis, earliest, prior = bounds(db, request, source, predicate, args)
    before, before_end = basis.start, basis.end
    prior_predicate = predicate + hour_cut(basis, "p.date", "p.hour")
    current = summarize(db, predicate, args, start, end)
    previous = summarize(db, prior_predicate, args, before, before_end) if before else None
    date_bucket = bucket(kind, start, end)
    dates = (*args, str(start), str(end))
    values = db.execute(f"""SELECT {date_bucket},{METRICS[metric]} FROM {source}
        WHERE {predicate} AND date BETWEEN ? AND ? GROUP BY 1""", dates)
    def button_counts(first, last, where=predicate):
        return dict(db.execute(f"""SELECT code,SUM(clicks) FROM pointing_buttons p {SOURCES}
            WHERE {where} AND date BETWEEN ? AND ? GROUP BY code""",
            (*args, str(first), str(last))))

    buttons = button_counts(start, end)
    button_delta = {}
    if current["clicks"] is not None and previous is not None and previous["clicks"] is not None:
        previous_buttons = button_counts(before, before_end, prior_predicate)
        codes = buttons.keys() | previous_buttons.keys()
        button_delta = comparison({code: buttons.get(code, 0) for code in codes},
                                  {code: previous_buttons.get(code, 0) for code in codes}, basis.whole)
    incomplete_distance = db.execute(f"""SELECT 1 FROM {source} WHERE {predicate}
        AND date BETWEEN ? AND ? AND distance_observed=0 LIMIT 1""", dates).fetchone()
    devices = [device for device in catalog(db, request)["devices"] if device["kind"] in ("mouse", "touchpad")]
    for device in devices:
        statuses = {item["status"] for item in device["identities"]}
        device["status"] = "connected" if "connected" in statuses else "unavailable" if "unavailable" in statuses else "disconnected"
    settings = [dict(row) for row in db.execute(f"""SELECT h.id,h.name,COALESCE(p.dpi,?) dpi,p.dpi IS NOT NULL configured
        FROM device_hardware h JOIN device_entities e ON e.id=h.device
        LEFT JOIN pointing_dpi p ON p.hardware=h.id WHERE {MOUSE_HARDWARE} AND e.kind IN ('mouse','touchpad')
        AND (?='' OR e.id=?) AND ?<>'touchpad' ORDER BY h.name,h.id""",
        (DEFAULT_DPI, request.get("device", ""), request.get("device", ""), request.get("device_kind") or ""))]
    return {"current": window(start, end), "metrics": current, "previous": previous,
            "delta": comparison(current, previous, basis.whole), "comparison_basis": basis.payload(),
            "trend": period_trend(db, predicate, args, kind, start, request, earliest),
            "timeline": series(values, start, end, kind),
            **patterns(db, source, METRICS[metric], predicate, args, (kind, start, end), prior, request["today"], earliest), "buttons": buttons, "button_delta": button_delta, "distance_partial": current["distance"] is not None and bool(incomplete_distance), "devices": devices, "settings": settings, "request_token": request.get("request_token")}
