"""One look at a period across every source: totals, comparisons and aligned bars for screen, keyboard, pointing, network and AI.

Why: the overview must never show a different figure than the page it links to, so it reuses each
page's own report and keeps only what a track needs. Tracks share one bucket axis (hours, days,
months), which lets the UI read all of them at the same moment. Depends on the five report modules
and patterns.py.
"""

import ai_reports
import analytics
import keyboard_reports
import network_reports
import pointing_reports
from pacing import current_hour
from patterns import bucket_keys, resolution
from periods import periods
from store import parse_date

SHARED = ("kind", "anchor", "start", "end", "today", "first_day", "now_hour")
TOP_APPS = 6


def track(identifier, total, previous, basis, values, ghost, recorded):
    """One row of the overview; a comparison needs both totals and a fair basis."""
    change = None
    if total is not None and previous is not None:
        change = {"seconds": total - previous, "percent": (total - previous) * 100 / previous if previous else None}
    return {"id": identifier, "total": total, "previous": previous, "delta": change, "basis": basis,
            "values": values, "ghost": ghost, "recorded": recorded}


def screen_track(db, shared):
    report = analytics.query(db, {**shared, "metric": "screen_time"})
    day = report["period"] == "day"
    recorded = report["current"]["observed_days"] > 0
    values = report["hours"] if day else [bucket["seconds"] if bucket["observed_days"] else None for bucket in report["chart"]]
    row = track("screen", report["current"]["total"] if recorded else None,
                report["previous"]["total"] if report["comparison"]["available"] else None, report["comparison_basis"],
                values, report["hours_ghost"] if day else report["ghost"], recorded)
    return row, report["apps"][:TOP_APPS], report["apps_total"]


def keyboard_track(db, shared):
    report = keyboard_reports.query(db, {**shared, "registered_only": True})
    previous = report["previous"]
    return track("keyboard", report["current"]["total"], previous["total"] if previous else None, report["comparison_basis"],
                 [point["value"] for point in report["timeline"]], report["ghost"], report["current"]["observed_days"] > 0)


def pointing_track(db, shared):
    report = pointing_reports.query(db, {**shared, "metric": "clicks"})
    total, previous = report["metrics"]["clicks"], report["previous"]
    return track("pointing", total, previous["clicks"] if previous else None, report["comparison_basis"],
                 [point["value"] for point in report["timeline"]], report["ghost"], total is not None)


def traffic(point):
    return None if point["rx"] is None and point["tx"] is None else (point["rx"] or 0) + (point["tx"] or 0)


def network_track(db, shared):
    report = network_reports.query(db, {**shared, "view": "overview", "include_live": False})
    total = traffic(report["current"])
    return track("network", total, traffic(report["previous"]) if report["previous"] else None, report["comparison_basis"],
                 [traffic(point) for point in report["chart"]],
                 [traffic(point) if point else None for point in report["ghost"]], total is not None)


def ai_track(db, shared, basis):
    report = ai_reports.glance(db, shared)
    return track("ai", report["total"] if report["recorded"] else None, report["previous"], basis,
                 report["values"], report["ghost"], report["recorded"]), report["models"]


def query(db, request):
    shared = {"kind": "day", **{key: request[key] for key in SHARED if request.get(key) is not None}}
    today = parse_date(shared["today"])
    earliest = db.execute("""SELECT MIN(first) FROM (SELECT MIN(date) first FROM days WHERE observed=1
        UNION ALL SELECT MIN(date) FROM keyboard_hours UNION ALL SELECT MIN(date) FROM pointing_hours
        UNION ALL SELECT MIN(day) FROM network_hours UNION ALL SELECT MIN(day) FROM ai_records)""").fetchone()[0]
    kind, start, end, _, _ = periods(shared, today, earliest)
    if kind == "all":
        # Every source starts on its own day; one explicit range keeps their bars on the same axis.
        shared = {**shared, "kind": "custom", "start": str(start), "end": str(end)}
    screen, apps, apps_total = screen_track(db, shared)
    keyboard = keyboard_track(db, shared)
    ai, models = ai_track(db, shared, keyboard["basis"])
    tracks = [screen, keyboard, pointing_track(db, shared), network_track(db, shared), ai]
    unit = resolution(shared["kind"], start, end)
    keys = [f"{key:02d}:00" if unit == "hour" else key for key, _, _ in bucket_keys(unit, start, end)]
    for item in tracks:
        # Wellbeing omits days still ahead; pad so every track covers the whole axis.
        item["values"] = [*item["values"][:len(keys)], *[None] * (len(keys) - len(item["values"]))]
        if kind == "all":
            item.update(previous=None, delta=None, ghost=[], basis={"mode": "none"})
    return {"period": kind, "current": {"start": str(start), "end": str(end)}, "unit": unit, "labels": keys,
            "now_hour": current_hour(shared, today) if kind == "day" and start == today else None,
            "tracks": tracks, "apps": apps, "apps_total": apps_total, "models": models,
            "request_token": request.get("request_token")}
