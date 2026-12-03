"""Stream and validate pointing and screen aggregate tables in version 10 backups."""

import json

from device_store import integer, opaque
from pointing_metrics import BACKUP_TABLES as POINTING, number
from screen_store import BACKUP_TABLES as SCREENS, validate_cell, validate_hour, validate_metadata
from store_dates import hour_key

TABLES = POINTING + SCREENS


def write(db, stream):
    stream.write("{")
    for index, table in enumerate(TABLES):
        stream.write(("," if index else "") + json.dumps(table) + ":[")
        for row_index, row in enumerate(db.execute(f"SELECT * FROM {table} ORDER BY 1,2")):
            stream.write(("," if row_index else "") + json.dumps(list(row), ensure_ascii=False))
        stream.write("]")
    stream.write("}")


def pointing_key(row):
    source, date, hour, offset, *_ = row
    return (opaque(source), *hour_key({"date": date, "hour": hour, "utc_offset": offset}))


def rows_of(table, rows):
    for row in rows:
        if table == "screen_sources":
            identifier, payload = row
            metadata = validate_metadata(json.loads(payload))
            if metadata["id"] != opaque(identifier):
                raise ValueError("Invalid screen identity")
            yield identifier, json.dumps(metadata, ensure_ascii=False)
        elif table == "screen_hours":
            yield validate_hour(row)
        elif table == "screen_grid":
            yield validate_cell(row)
        elif table == "pointing_dpi":
            identifier, dpi = row
            yield opaque(identifier), integer(dpi, 100, 32000)
        else:
            key = pointing_key(row)
            if table == "pointing_hours":
                clicks, doubles, counts, observed, contact, up, down, left, right, active, vertical, horizontal = row[4:]
                yield (*key, integer(clicks, 0, 2**53 - 1), integer(doubles, 0, clicks),
                       number(counts), integer(observed, 0, 1), *(number(value) for value in (contact, up, down, left, right)),
                       integer(active, 0, 64 * 3_600_000), integer(vertical, 0, 1), integer(horizontal, 0, 1))
            elif table == "pointing_buttons":
                code, clicks = row[4:]
                yield *key, integer(code, 0x100, 0x2e7), integer(clicks, 1, 2**53 - 1)
            else:
                lease, session, duration = row[4:]
                yield *key, opaque(lease), integer(session, 1, 2**53 - 1), integer(duration, 0, 3_600_000)


def restore(db, data):
    if not isinstance(data, dict) or set(data) != set(TABLES):
        raise ValueError("Invalid device statistics backup")
    for table in TABLES:
        rows = data[table]
        if not isinstance(rows, list):
            raise ValueError("Invalid device statistics rows")
        fields = ",".join("?" for _ in db.execute(f"PRAGMA table_info({table})"))
        db.executemany(f"INSERT INTO {table} VALUES({fields})", rows_of(table, rows))
