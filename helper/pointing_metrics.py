"""Store acknowledged pointer aggregates and convert historical raw counts at report time."""

import math

from device_store import integer, opaque
from pointing_store import record as save_devices
from store_dates import hour_key

HOUR_METRICS = ("clicks", "doubles", "counts", "contact_mm", "up", "down", "leftward", "rightward", "active_ms")
BACKUP_TABLES = ("pointing_dpi", "pointing_hours", "pointing_buttons", "pointing_sessions")
SCHEMA = (
    """CREATE TABLE pointing_dpi(hardware TEXT PRIMARY KEY REFERENCES device_hardware(id) ON DELETE CASCADE,
        dpi INTEGER NOT NULL CHECK(dpi BETWEEN 100 AND 32000)) WITHOUT ROWID""",
    """CREATE TABLE pointing_hours(source TEXT REFERENCES pointing_sources(id) ON DELETE CASCADE,
        date TEXT, hour INTEGER, utc_offset INTEGER, clicks INTEGER NOT NULL, doubles INTEGER NOT NULL, counts REAL NOT NULL,
        distance_observed INTEGER NOT NULL, contact_mm REAL NOT NULL, up REAL NOT NULL, down REAL NOT NULL,
        leftward REAL NOT NULL, rightward REAL NOT NULL, active_ms INTEGER NOT NULL,
        vertical_observed INTEGER NOT NULL, horizontal_observed INTEGER NOT NULL,
        PRIMARY KEY(source,date,hour,utc_offset)) WITHOUT ROWID""",
    """CREATE TABLE pointing_buttons(source TEXT, date TEXT, hour INTEGER, utc_offset INTEGER, code INTEGER,
        clicks INTEGER NOT NULL, PRIMARY KEY(source,date,hour,utc_offset,code),
        FOREIGN KEY(source,date,hour,utc_offset) REFERENCES pointing_hours ON DELETE CASCADE) WITHOUT ROWID""",
    """CREATE TABLE pointing_sessions(source TEXT, date TEXT, hour INTEGER, utc_offset INTEGER,
        lease TEXT, session INTEGER, duration_ms INTEGER NOT NULL,
        PRIMARY KEY(source,date,hour,utc_offset,lease,session),
        FOREIGN KEY(source,date,hour,utc_offset) REFERENCES pointing_hours ON DELETE CASCADE) WITHOUT ROWID""",
    "CREATE INDEX pointing_hours_date ON pointing_hours(date,source,hour)",
    "CREATE INDEX pointing_buttons_date ON pointing_buttons(date,source,hour)",
    "CREATE INDEX pointing_sessions_date ON pointing_sessions(date,source,hour)",
)

ADD_HOURS = ",".join(f"{field}={field}+excluded.{field}" for field in HOUR_METRICS)

# Composite devices can have measured mouse movement even when suggested as keyboards.
MOUSE_HARDWARE = """(h.kind='mouse' OR EXISTS (
    SELECT 1 FROM device_history history JOIN pointing_sources source ON source.id=history.source
    WHERE history.hardware=h.id AND history.scope='pointing' AND source.kind='mouse'))"""


def number(value, maximum=1e15):
    if type(value) not in (int, float) or not math.isfinite(value) or not 0 <= value <= maximum:
        raise ValueError("Invalid activity measurement")
    return value


def write_batch(db, lease, devices):
    if not isinstance(devices, list) or len(devices) > 64:
        raise ValueError("Invalid pointing batch")
    if not devices:
        return False
    # The keyboard receipt owns this transaction, including pointer identities and counters.
    save_devices(db, devices, transactional=False)
    seen = set()
    for device in devices:
        source = opaque(device["id"])
        if source in seen or not isinstance(device["hours"], list) or len(device["hours"]) > 8:
            raise ValueError("Invalid pointing batch")
        seen.add(source)
        for hour in device["hours"]:
            key = (source, *hour_key(hour))
            doubles = integer(hour["doubles"], 0, 2**47)
            counts = number(hour["counts"])
            vertical, horizontal = hour.get("scroll_axes", [True, True])
            observed = hour["distance_observed"]
            if any(type(value) is not bool for value in (observed, vertical, horizontal)) or len(hour["scroll"]) != 4:
                raise ValueError("Invalid pointing hour")
            contact = number(hour["contact_mm"])
            scroll = tuple(number(amount) for amount in hour["scroll"])
            active = integer(hour["active_ms"], 0, 64 * 3_600_000)
            buttons = [(integer(int(code), 0x100, 0x2e7), integer(clicks, 1, 2**47))
                       for code, clicks in hour["buttons"].items()]
            db.execute(f"""INSERT INTO pointing_hours VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(source,date,hour,utc_offset) DO UPDATE SET {ADD_HOURS},
                distance_observed=MAX(distance_observed,excluded.distance_observed),
                vertical_observed=MAX(vertical_observed,excluded.vertical_observed),
                horizontal_observed=MAX(horizontal_observed,excluded.horizontal_observed)""",
                (*key, sum(clicks for _, clicks in buttons), doubles, counts, int(observed), contact, *scroll, active, int(vertical), int(horizontal)))
            db.executemany("""INSERT INTO pointing_buttons VALUES(?,?,?,?,?,?)
                ON CONFLICT(source,date,hour,utc_offset,code) DO UPDATE SET clicks=clicks+excluded.clicks""",
                ((*key, code, clicks) for code, clicks in buttons))
            db.executemany("""INSERT INTO pointing_sessions VALUES(?,?,?,?,?,?,?)
                ON CONFLICT(source,date,hour,utc_offset,lease,session) DO UPDATE
                SET duration_ms=duration_ms+excluded.duration_ms""",
                ((*key, lease, integer(int(session), 1, 2**53 - 1), integer(duration, 0, 3_600_000))
                 for session, duration in hour["sessions"].items()))
    return True


def set_dpi(db, request):
    hardware = opaque(request["hardware"])
    dpi = integer(request["dpi"], 100, 32000)
    with db:
        if not db.execute(f"""SELECT 1 FROM device_hardware h JOIN device_entities e ON e.id=h.device
                          WHERE h.id=? AND {MOUSE_HARDWARE} AND e.kind IN ('mouse','touchpad')""", (hardware,)).fetchone():
            raise ValueError("Choose a saved mouse")
        db.execute("INSERT INTO pointing_dpi VALUES(?,?) ON CONFLICT(hardware) DO UPDATE SET dpi=excluded.dpi",
                   (hardware, dpi))
    return {"dpi": dpi}
