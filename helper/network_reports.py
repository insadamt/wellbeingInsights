"""Period reports and reversible Wi-Fi groups for the Digital Activity archive."""

import datetime as dt
import json
import time
import uuid

from network_record import STALE_MS
from network_schema import GROUP_ICONS, safe_label, valid_id
from periods import DAY, month_start, periods
from store import parse_date


# ============================================================
# Reports
# ============================================================

PAGE_SIZE = 30
VIEWS = ("overview", "interfaces", "connections", "history")


def totals(db, start, end):
    return dict(db.execute("""SELECT SUM(rx) AS rx,SUM(tx) AS tx,SUM(observed_ms) AS observed_ms,
                              MAX(peak_rx) AS peak_rx,MAX(peak_tx) AS peak_tx
                              FROM network_hours WHERE day BETWEEN ? AND ?""", (str(start), str(end))).fetchone())


def delta(current, previous):
    if current is None or previous is None:
        return None
    change = current - previous
    return {"seconds": change, "percent": change * 100 / previous if previous else (0 if not change else None)}


def chart(db, start, end, kind):
    span = (end - start).days
    if kind == "day":
        expression = "printf('%02d',hour)"
        keys = [(f"{hour:02d}", f"{start}T{hour:02d}:00", f"{hour:02d}:00") for hour in range(24)]
    elif span < 120 or kind == "year":
        expression = "day"
        keys = [(str(start + DAY * offset), str(start + DAY * offset), "") for offset in range(span + 1)]
    else:
        yearly = span >= 365 * 6
        expression = "substr(day,1,4)" if yearly else "substr(day,1,7)"
        date = start.replace(month=1 if yearly else start.month, day=1)
        keys = []
        while date <= end:
            key = str(date.year).zfill(4) if yearly else date.isoformat()[:7]
            keys.append((key, date.isoformat() if yearly else key, key if yearly else ""))
            if date.year == 9999 and (yearly or date.month == 12):
                break
            date = month_start(date, 12 if yearly else 1)
    values = {row["bucket"]: (row["rx"], row["tx"]) for row in db.execute(
        f"""SELECT {expression} AS bucket,SUM(rx) AS rx,SUM(tx) AS tx
            FROM network_hours WHERE day BETWEEN ? AND ? GROUP BY bucket""", (str(start), str(end)))}
    return [{"date": date, "day": str(start) if kind == "day" else date, "label": label,
             "rx": values[key][0] if key in values else None,
             "tx": values[key][1] if key in values else None} for key, date, label in keys]


def runtime(db, enabled):
    row = db.execute("SELECT sampled_ms,state,live FROM network_runtime").fetchone() if enabled else None
    age = time.time_ns() // 1_000_000 - row["sampled_ms"] if row else STALE_MS + 1
    if not 0 <= age <= STALE_MS:
        return {"state": "unavailable", "speed": None, "interfaces": {}, "fresh": False}
    return {"state": row["state"], "fresh": row["state"] != "unavailable", **json.loads(row["live"])}


def interfaces(db, start, end, live):
    result = []
    for row in db.execute("""SELECT i.*,t.rx,t.tx FROM network_interfaces i LEFT JOIN
                             (SELECT interface_id,SUM(rx) AS rx,SUM(tx) AS tx FROM network_interface_hours
                              WHERE day BETWEEN ? AND ? GROUP BY interface_id) t ON i.id=t.interface_id
                             ORDER BY i.physical DESC,i.name COLLATE NOCASE,i.id""", (str(start), str(end))):
        observation = live["interfaces"].get(row["id"])
        result.append({**dict(row), "status": ("unknown" if not live["fresh"] else "absent" if observation is None
                                               else "up" if observation["carrier"] else "down"),
                       "rate": observation["rate"] if observation else None})
    return result


def connection_catalog(db, start, end, live):
    active = {item["network_id"] for item in live["interfaces"].values() if item["network_id"]}
    networks = [dict(row, connected=row["id"] in active, type="network", icon="wifi") for row in db.execute("""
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
        groups.append({**dict(row), "members": members, "type": "group",
                       "connected": any(member["connected"] for member in members),
                       "rx": sum(member["rx"] or 0 for member in members) if any(member["rx"] is not None for member in members) else None,
                       "tx": sum(member["tx"] or 0 for member in members) if any(member["tx"] is not None for member in members) else None})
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
        GROUP BY g.id,CASE WHEN g.id IS NULL THEN n.id END ORDER BY SUM(d.rx)+SUM(d.tx) DESC,name,id LIMIT 20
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


def history(db, request, start, end, live):
    scope, args = history_scope(request)
    selected = f"""WITH sessions AS (
        SELECT s.*,i.name AS interface,n.name AS name,SUM(d.duration_ms) AS duration_ms,SUM(d.rx) AS rx,SUM(d.tx) AS tx
        FROM network_sessions s JOIN network_names n ON s.network_id=n.id
        JOIN network_interfaces i ON s.interface_id=i.id
        LEFT JOIN network_session_days d ON d.session_id=s.id AND d.day BETWEEN ? AND ?
        WHERE s.last_day>=? AND s.start_day<=? {scope} GROUP BY s.id
    )"""
    params = (str(start), str(end), str(start), str(end), *args)
    summary = dict(db.execute(selected + """
        SELECT COUNT(*) AS sessions,SUM(CASE WHEN start_day BETWEEN ? AND ? THEN connected_here ELSE 0 END) AS connections,
               SUM(rx) AS rx,SUM(tx) AS tx,AVG(duration_ms) AS average_ms,MAX(duration_ms) AS longest_ms
        FROM sessions""", (*params, str(start), str(end))).fetchone())
    page = request.get("page", 0)
    if type(page) is not int or not 0 <= page <= 1_000_000:
        raise ValueError("Invalid Network history page")
    page = min(page, max(0, (summary["sessions"] - 1) // PAGE_SIZE))
    sessions = [dict(row, ended=bool(row["ended"]) or not live["fresh"]) for row in db.execute(
        selected + "SELECT * FROM sessions ORDER BY start_ms DESC,id DESC LIMIT ? OFFSET ?",
        (*params, PAGE_SIZE, page * PAGE_SIZE))]
    return {"summary": summary, "sessions": sessions, "page": page, "page_size": PAGE_SIZE}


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
    kind, start, end, prior_start, prior_end = periods(request, today, earliest)
    finish = min(end, today)
    live = runtime(db, request.get("include_live", True) is not False)
    result = {"view": view, "request_token": request.get("request_token"), "state": live["state"],
              "current": {"start": str(start), "end": str(end)}}
    if view == "overview":
        current = totals(db, start, finish)
        previous = totals(db, prior_start, prior_end) if prior_start else {}
        result["current"].update(current)
        result.update({
            "live": live["speed"],
            "delta_rx": delta(current["rx"], previous.get("rx")),
            "delta_tx": delta(current["tx"], previous.get("tx")),
            "chart": chart(db, start, end, kind),
            "rankings": rankings(db, start, finish),
        })
    elif view == "interfaces":
        result["interfaces"] = interfaces(db, start, finish, live)
    else:
        result.update(connection_catalog(db, start, finish, live))
        if view == "history":
            result.update(history(db, request, start, finish, live))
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
