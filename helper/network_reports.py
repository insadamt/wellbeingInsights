"""Period reports and reversible Wi-Fi groups for the Digital Activity archive.

Why: hourly traffic (overview, interfaces) is compared with the previous period
up to the same hour, while per-connection traffic is kept per day and so is
compared up to the same day. Charts also carry the whole previous period, a
weekday-by-hour rhythm and a year of days. Depends on pacing.py, patterns.py,
periods.py and the store.
"""

import datetime as dt
import json
import time
import uuid

from network_schema import STALE_MS, GROUP_ICONS, safe_label, valid_id
from pacing import bucket_sql, comparison_basis, current_hour, grouped, hour_cut, marked, range_sql, trend_entries, trend_windows, whole_before
from patterns import aligned, bucket_keys, bucket_sql as chart_bucket, calendar, recorded_days, resolution, rhythm
from periods import periods
from store import parse_date


# ============================================================
# Reports
# ============================================================

PAGE_SIZE = 30
VIRTUAL_ROWS = 40
VIEWS = ("overview", "interfaces", "connections", "history")


def totals(db, start, end, cut=""):
    return dict(db.execute(f"""SELECT SUM(rx) AS rx,SUM(tx) AS tx,SUM(observed_ms) AS observed_ms,
                              MAX(peak_rx) AS peak_rx,MAX(peak_tx) AS peak_tx
                              FROM network_hours WHERE day BETWEEN ? AND ?{cut}""", (str(start), str(end))).fetchone())


def delta(current, previous):
    if current is None or previous is None:
        return None
    change = current - previous
    return {"seconds": change, "percent": change * 100 / previous if previous else (0 if not change else None)}


def traffic_source(interface_id=""):
    """(table, extra predicate, its arguments) for the whole machine or one interface."""
    return ("network_interface_hours", " AND interface_id=?", (interface_id,)) if interface_id else ("network_hours", "", ())


def chart(db, start, end, kind, interface_id=""):
    source, constraint, args = traffic_source(interface_id)
    unit = resolution(kind, start, end)
    values = {row["bucket"]: (row["rx"], row["tx"]) for row in db.execute(
        f"""SELECT {chart_bucket(unit, "day")} AS bucket,SUM(rx) AS rx,SUM(tx) AS tx
            FROM {source} WHERE day BETWEEN ? AND ?{constraint} GROUP BY bucket""", (str(start), str(end), *args))}
    points = []
    for key, first, _ in bucket_keys(unit, start, end):
        rx, tx = values.get(key, (None, None))
        # A yearly bucket is dated by its first day; the UI recognises hours and years by their label.
        date = f"{start}T{key:02d}:00" if unit == "hour" else str(first) if unit == "year" else key
        points.append({"date": date, "day": str(start) if unit == "hour" else date,
                       "label": f"{key:02d}:00" if unit == "hour" else key if unit == "year" else "", "rx": rx, "tx": tx})
    return points


def traffic_patterns(db, period, today, earliest, points, interface_id=""):
    """The previous period's traffic beside each chart point, the hourly rhythm and, for a year, one total per day."""
    kind, start, end, before, before_end = period
    source, constraint, args = traffic_source(interface_id)
    ghost = [{"rx": point["rx"], "tx": point["tx"]} for point in chart(db, before, before_end, kind, interface_id)] if before else []
    span = recorded_days(start, end, today, earliest)
    return {"ghost": aligned(ghost, points) if before else [],
            "rhythm": rhythm(db, source, "SUM(rx+tx)", "1" + constraint, args, span, "day") if kind != "day" else None,
            "calendar": calendar(db.execute(f"SELECT day,SUM(rx+tx) FROM {source} WHERE day BETWEEN ? AND ?{constraint} GROUP BY day",
                                            (str(start), str(end), *args)), start, end) if kind == "year" else None}


def runtime(db, enabled):
    row = db.execute("SELECT sampled_ms,state,live FROM network_runtime").fetchone() if enabled else None
    age = time.time_ns() // 1_000_000 - row["sampled_ms"] if row else STALE_MS + 1
    if not 0 <= age <= STALE_MS:
        return {"state": "unavailable", "speed": None, "interfaces": {}, "fresh": False}
    return {"state": row["state"], "fresh": row["state"] != "unavailable", **json.loads(row["live"])}


def comparison(current, previous, whole):
    previous = previous or {}
    return {f"delta_{key}": marked(delta(current[key], previous.get(key)), whole) for key in ("rx", "tx")}


def traffic_sums(entries):
    result = {}
    for key in ("rx", "tx"):
        values = [entry[key] for entry in entries if entry[key] is not None]
        result[key] = sum(values) if values else None
    return result


def interface_baselines(db, basis):
    if basis is None or basis.start is None:
        return {}
    return {row["interface_id"]: dict(row) for row in db.execute(f"""
        SELECT interface_id,SUM(rx) AS rx,SUM(tx) AS tx FROM network_interface_hours
        WHERE day BETWEEN ? AND ?{hour_cut(basis, "day")} GROUP BY interface_id""", (str(basis.start), str(basis.end)))}


def network_baselines(db, basis):
    if basis is None or basis.start is None:
        return {}
    return {row["network_id"]: dict(row) for row in db.execute("""
        SELECT s.network_id,SUM(d.rx) AS rx,SUM(d.tx) AS tx
        FROM network_session_days d JOIN network_sessions s ON d.session_id=s.id
        WHERE d.day BETWEEN ? AND ? GROUP BY s.network_id""", (str(basis.start), str(basis.end)))}


def interfaces(db, start, end, live, basis=None, interface_id=""):
    """(rows, number left out). Containers leave hundreds of dead virtual links behind, so only the busiest virtual
    interfaces of the period are listed, beside every physical one and the one that was asked for."""
    previous, whole = interface_baselines(db, basis), basis is not None and basis.whole
    result, virtual = [], []
    for row in db.execute("""SELECT i.*,t.rx,t.tx FROM network_interfaces i LEFT JOIN
                             (SELECT interface_id,SUM(rx) AS rx,SUM(tx) AS tx FROM network_interface_hours
                              WHERE day BETWEEN ? AND ? GROUP BY interface_id) t ON i.id=t.interface_id
                             ORDER BY i.physical DESC,i.name COLLATE NOCASE,i.id""", (str(start), str(end))):
        observation = live["interfaces"].get(row["id"])
        (result if row["physical"] or row["id"] == interface_id else virtual).append({**dict(row), **comparison(row, previous.get(row["id"]), whole), "status": ("unknown" if not live["fresh"] else "absent" if observation is None
                                               else "up" if observation["carrier"] else "down"),
                       "rate": observation["rate"] if observation else None})
    # The sort is stable, so equally quiet interfaces stay in name order with the existing ones first.
    virtual.sort(key=lambda item: (-((item["rx"] or 0) + (item["tx"] or 0)), item["id"] not in live["interfaces"]))
    listed = [item for item in virtual if item["rx"] or item["tx"] or item["id"] in live["interfaces"]][:VIRTUAL_ROWS]
    return result + listed, len(virtual) - len(listed)


def connection_catalog(db, start, end, live, basis=None):
    previous, whole = network_baselines(db, basis), basis is not None and basis.whole
    active = {item["network_id"] for item in live["interfaces"].values() if item["network_id"]}
    networks = [dict(row, connected=row["id"] in active, type="network", icon="wifi",
                     **comparison(row, previous.get(row["id"]), whole)) for row in db.execute("""
        WITH traffic AS (
            SELECT s.network_id,SUM(d.rx) AS rx,SUM(d.tx) AS tx
            FROM network_session_days d JOIN network_sessions s ON d.session_id=s.id
            WHERE d.day BETWEEN ? AND ? GROUP BY s.network_id)
        SELECT n.id,n.name,m.group_id,t.rx,t.tx FROM network_names n
        LEFT JOIN network_members m ON m.network_id=n.id LEFT JOIN traffic t ON t.network_id=n.id
        ORDER BY n.name COLLATE NOCASE,n.id""", (str(start), str(end)))]
    grouped = {}
    for network in networks:
        grouped.setdefault(network["group_id"], []).append(network)
    groups = []
    for row in db.execute("SELECT * FROM network_groups ORDER BY name COLLATE NOCASE,id"):
        members = grouped.get(row["id"], [])
        current = traffic_sums(members)
        baseline = traffic_sums([previous[member["id"]] for member in members if member["id"] in previous])
        groups.append({**dict(row), "members": members, "type": "group",
                       "connected": any(member["connected"] for member in members),
                       **current, **comparison(current, baseline, whole)})
    return {"groups": groups, "networks": networks, "icons": GROUP_ICONS}


def rankings(db, start, end):
    return [dict(row) for row in db.execute("""
        SELECT COALESCE(g.id,n.id) AS id,COALESCE(g.name,n.name) AS name,COALESCE(g.icon,'wifi') AS icon,
               CASE WHEN g.id IS NULL THEN 'network' ELSE 'group' END AS type,
               SUM(d.rx) AS rx,SUM(d.tx) AS tx
        FROM network_session_days d JOIN network_sessions s ON s.id=d.session_id
        JOIN network_interfaces i ON i.id=s.interface_id JOIN network_names n ON n.id=s.network_id
        LEFT JOIN network_members m ON m.network_id=n.id LEFT JOIN network_groups g ON g.id=m.group_id
        WHERE d.day BETWEEN ? AND ? AND i.physical=1 AND d.rx IS NOT NULL
        GROUP BY g.id,CASE WHEN g.id IS NULL THEN n.id END ORDER BY SUM(d.rx)+SUM(d.tx) DESC,name,id
        """, (str(start), str(end)))]


def history_scope(request):
    kind, identifier = request.get("scope", "global"), request.get("scope_id", "")
    if kind == "global":
        return "AND i.physical=1", ()
    if kind == "network":
        return "AND s.network_id=?", (identifier,)
    if kind == "group":
        return "AND s.network_id IN (SELECT network_id FROM network_members WHERE group_id=?)", (identifier,)
    raise ValueError("Unknown Network history scope")


# A stored session ends whenever the recorder restarts or the signal drops for a moment. On the same network after a
# break this short, a person is still in the same session, so reports join the pieces; the archive keeps them.
SAME_SESSION_MS = 120_000


def history(db, request, start, end, live, today, basis):
    scope, args = history_scope(request)
    selected = f"""WITH ordered AS (
        SELECT *,LAG(last_ms) OVER line AS before_ms,LAG(network_id) OVER line AS before_network
        FROM network_sessions WINDOW line AS (PARTITION BY interface_id ORDER BY start_ms,id)
    ), numbered AS (
        SELECT *,SUM(CASE WHEN before_network=network_id AND start_ms-before_ms<={SAME_SESSION_MS} THEN 0 ELSE 1 END)
               OVER (PARTITION BY interface_id ORDER BY start_ms,id) AS visit
        FROM ordered
    ), pieces AS (
        SELECT *,FIRST_VALUE(id) OVER part AS first_id,LEAD(id) OVER part IS NULL AS newest
        FROM numbered WINDOW part AS (PARTITION BY interface_id,visit ORDER BY start_ms,id)
    ), sessions AS (
        SELECT s.first_id AS id,s.interface_id,s.network_id,i.name AS interface,n.name AS name,
               MIN(s.start_ms) AS start_ms,MAX(s.last_ms) AS last_ms,MIN(s.start_day) AS start_day,MAX(s.last_day) AS last_day,
               MAX(CASE WHEN s.newest THEN s.ended END) AS ended,
               SUM(d.duration_ms) AS duration_ms,SUM(d.rx) AS rx,SUM(d.tx) AS tx
        FROM pieces s JOIN network_names n ON s.network_id=n.id
        JOIN network_interfaces i ON s.interface_id=i.id
        LEFT JOIN network_session_days d ON d.session_id=s.id AND d.day BETWEEN ? AND ?
        WHERE 1 {scope} GROUP BY s.interface_id,s.visit HAVING MAX(s.last_day)>=? AND MIN(s.start_day)<=?
    )"""
    def params(first, last):
        return (str(first), str(last), *args, str(first), str(last))

    def summarize(first, last):
        return dict(db.execute(selected + """
            SELECT COUNT(*) AS sessions,SUM(rx) AS rx,SUM(tx) AS tx,AVG(duration_ms) AS average_ms,MAX(duration_ms) AS longest_ms
            FROM sessions""", params(first, last)).fetchone())

    summary = summarize(start, end)
    previous = summarize(basis.start, basis.end) if basis.start else {}
    # The average length is the one figure here that does not add up.
    comparisons = {key: marked(delta(value, previous.get(key)), basis.whole and key != "average_ms") if previous.get("sessions") else None
                   for key, value in summary.items()}
    page = request.get("page", 0)
    if type(page) is not int or not 0 <= page <= 1_000_000:
        raise ValueError("Invalid Network history page")
    orders = {"recent": "start_day DESC,start_ms DESC,id DESC",
              "oldest": "start_day ASC,start_ms ASC,id ASC",
              "duration": "start_day DESC,duration_ms DESC,start_ms DESC,id DESC"}
    order = orders.get(request.get("history_sort", "recent"))
    if not order:
        raise ValueError("Invalid Network history sort")
    # Separate only positively observed live sessions, and only when the selected range includes today.
    live_day = str(today) if start <= today <= end and live["fresh"] and live["state"] == "ready" else ""
    current = [dict(row, ended=False) for row in db.execute(
        selected + "SELECT * FROM sessions WHERE ended=0 AND last_day=? ORDER BY start_ms DESC,id DESC",
        (*params(start, end), live_day))]
    timeline_count = summary["sessions"] - len(current)
    page = min(page, max(0, (timeline_count - 1) // PAGE_SIZE))
    sessions = [dict(row, ended=True) for row in db.execute(
        selected + f"SELECT * FROM sessions WHERE ended!=0 OR last_day!=? ORDER BY {order} LIMIT ? OFFSET ?",
        (*params(start, end), live_day, PAGE_SIZE, page * PAGE_SIZE))]
    return {"summary": summary, "comparisons": comparisons, "current_sessions": current,
            "sessions": sessions, "timeline_count": timeline_count, "page": page, "page_size": PAGE_SIZE}

def period_trend(db, kind, start, today, earliest, interface_id=""):
    """Full rx and tx of the seven periods ending with the selected one, for the whole machine or one interface."""
    windows = trend_windows(kind, start)
    if not windows:
        return []
    source, constraint = ("network_interface_hours", " AND interface_id=?") if interface_id else ("network_hours", "")
    rows = grouped(db, f"SELECT {bucket_sql('day', windows)},SUM(rx),SUM(tx) FROM {source} "
                   f"WHERE {range_sql('day', windows, today)}{constraint} GROUP BY 1",
                   (interface_id,) if interface_id else (), ("rx", "tx"))
    return trend_entries(windows, rows, {"rx": 0, "tx": 0}, earliest)


def scoped_trend(db, request, kind, start, today, earliest):
    """Full rx and tx of the seven periods for the history scope (all physical, one network or one group)."""
    windows = trend_windows(kind, start)
    if not windows:
        return []
    scope, args = history_scope(request)
    rows = grouped(db, f"""SELECT {bucket_sql('d.day', windows)},SUM(d.rx),SUM(d.tx)
        FROM network_session_days d JOIN network_sessions s ON s.id=d.session_id
        JOIN network_interfaces i ON i.id=s.interface_id
        WHERE {range_sql('d.day', windows, today)} {scope} GROUP BY 1""", args, ("rx", "tx"))
    return trend_entries(windows, rows, {"rx": 0, "tx": 0}, earliest)


def query(db, request):
    # Charts, totals and rows must see the same committed sample.
    with db:
        db.execute("BEGIN")
        return build_report(db, request)


def build_report(db, request):
    view = request.get("view", "overview")
    if view not in VIEWS:
        raise ValueError("Unknown Network view")
    today = parse_date(request.get("today", dt.date.today().isoformat()))
    earliest = db.execute("""SELECT MIN(day) FROM (SELECT MIN(day) AS day FROM network_interface_hours
                              UNION ALL SELECT MIN(start_day) FROM network_sessions)""").fetchone()[0]
    period = periods(request, today, earliest)
    kind, start, end, _, _ = period
    whole = whole_before(request)
    # Hourly traffic is cut at the current hour; per-connection traffic only per day.
    hourly = comparison_basis(*period, today, current_hour(request, today), hourly=True, recorded_from=earliest, whole=whole)
    daily = comparison_basis(*period, today, current_hour(request, today), hourly=False, recorded_from=earliest, whole=whole)
    finish = min(end, today)
    live = runtime(db, request.get("include_live", True) is not False)
    result = {"view": view, "request_token": request.get("request_token"), "state": live["state"],
              "current": {"start": str(start), "end": str(end)}}
    if view == "overview":
        current = totals(db, start, finish)
        previous = totals(db, hourly.start, hourly.end, hour_cut(hourly, "day")) if hourly.start else {}
        result["current"].update(current)
        result.update({
            "previous": {key: previous[key] for key in ("rx", "tx")} if previous else None,
            "comparison_basis": hourly.payload(), "trend": period_trend(db, kind, start, today, earliest),
            "live": live["speed"],
            "delta_rx": marked(delta(current["rx"], previous.get("rx")), hourly.whole),
            "delta_tx": marked(delta(current["tx"], previous.get("tx")), hourly.whole),
            "chart": chart(db, start, end, kind),
            "rankings": rankings(db, start, finish),
        })
        result.update(traffic_patterns(db, period, today, earliest, len(result["chart"])))
    elif view == "interfaces":
        interface_id = request.get("interface_id", "")
        if interface_id and not valid_id(interface_id, 64):
            raise ValueError("Invalid Network interface")
        result["interfaces"], result["omitted"] = interfaces(db, start, finish, live, hourly, interface_id)
        result["comparison_basis"] = hourly.payload()
        if interface_id:
            result.update(interface_id=interface_id, chart=chart(db, start, end, kind, interface_id),
                          trend=period_trend(db, kind, start, today, earliest, interface_id))
            result.update(traffic_patterns(db, period, today, earliest, len(result["chart"]), interface_id))
    else:
        result["comparison_basis"] = daily.payload()
        if view == "connections":
            result.update(connection_catalog(db, start, finish, live, daily))
        else:
            result.update(connection_catalog(db, start, finish, live))
        if view == "history":
            result.update(history(db, request, start, finish, live, today, daily),
                          trend=scoped_trend(db, request, kind, start, today, earliest))
    return result


# ============================================================
# Group editing
# ============================================================

def manage_group(db, request):
    operation = request["operation"]
    group_id = request.get("group_id") or ""
    if group_id and not valid_id(group_id, 32):
        raise ValueError("Invalid Network group")
    with db:
        db.execute("BEGIN IMMEDIATE")
        if group_id and not db.execute("SELECT 1 FROM network_groups WHERE id=?", (group_id,)).fetchone():
            raise ValueError("Network group no longer exists")
        if operation == "network_group_remove":
            if not group_id:
                raise ValueError("Choose a Network group")
            db.execute("DELETE FROM network_groups WHERE id=?", (group_id,))
            return {"group_id": group_id}
        name, icon, members = request.get("name"), request.get("icon"), request.get("members")
        if not isinstance(name, str) or not safe_label(name.strip(), 80) or icon not in GROUP_ICONS:
            raise ValueError("Choose a name and icon")
        if (not isinstance(members, list) or not 2 <= len(members) <= 500
                or any(not isinstance(member, str) for member in members) or len(set(members)) != len(members)):
            raise ValueError("Select at least two different networks")
        for member in members:
            row = db.execute("""SELECT m.group_id FROM network_names n LEFT JOIN network_members m
                              ON n.id=m.network_id WHERE n.id=?""", (member,)).fetchone()
            if row is None or row["group_id"] not in (None, group_id):
                raise ValueError("A selected network is unavailable or already belongs to another group")
        group_id = group_id or uuid.uuid4().hex
        db.execute("""INSERT INTO network_groups VALUES(?,?,?)
                    ON CONFLICT(id) DO UPDATE SET name=excluded.name,icon=excluded.icon""", (group_id, name.strip(), icon))
        db.execute("DELETE FROM network_members WHERE group_id=?", (group_id,))
        db.executemany("INSERT INTO network_members VALUES(?,?)", ((group_id, member) for member in members))
    return {"group_id": group_id}
