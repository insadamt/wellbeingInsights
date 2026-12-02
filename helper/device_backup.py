"""Round-trip approved device assignments and observed timing through validated archive candidates."""

from device_registry import kind
from device_store import integer, name, opaque
from device_presence import TRANSPORTS, timestamp

COLUMNS = {
    "device_entities": ("id", "name", "kind"),
    "device_links": ("scope", "source", "device"),
    "device_connections": ("id", "name", "transport", "parent", "present", "detected_since", "last_connected", "last_seen", "uncertain", "user_transport"),
    "device_legacy_sources": ("source", "claimed"),
    "device_interfaces": ("connection", "scope", "source", "name", "kind"),
}

HARDWARE_COLUMNS = {
    "device_hardware": ("id", "name", "kind", "transport", "device", "original_device", "legacy", "present", "last_seen"),
    "device_history": ("scope", "source", "hardware", "reader"),
    "device_evidence": ("scope", "source", "hardware"),
}


def backup_data(db):
    return {table: [dict(row) for row in db.execute(f"SELECT * FROM {table}")] for table in COLUMNS | HARDWARE_COLUMNS}


def restore(db, data, version):
    tables = COLUMNS | HARDWARE_COLUMNS if version >= 9 else COLUMNS
    if not isinstance(data, dict) or set(data) != set(tables):
        raise ValueError("Invalid device backup")
    for table, columns in tables.items():
        if not isinstance(data[table], list):
            raise ValueError("Invalid device backup rows")
        for row in data[table]:
            if not isinstance(row, dict) or set(row) != set(columns):
                raise ValueError("Invalid device backup fields")
            for key, value in row.items():
                if key in ("device", "original_device") and table == "device_hardware" and value is None:
                    continue
                if key in ("id", "source", "device", "connection", "parent", "hardware", "original_device"):
                    opaque(value)
                elif key == "name":
                    name(value, device_name="device")
                elif key == "kind":
                    kind(value)
                elif key == "scope" and value not in ("keyboard", "pointing"):
                    raise ValueError("Invalid source scope")
                elif key == "user_transport" and value not in ("", "usb", "dongle"):
                    raise ValueError("Invalid connection mode")
                elif key == "transport" and value not in (TRANSPORTS if table == "device_hardware" else ("usb", "bluetooth", "internal")):
                    raise ValueError("Invalid transport")
                elif key in ("present", "uncertain", "claimed", "legacy", "reader"):
                    integer(value, 0, 1)
                elif key in ("detected_since", "last_connected", "last_seen") and value is not None:
                    timestamp(value)
            db.execute(f"INSERT INTO {table}({','.join(columns)}) VALUES({','.join('?' for _ in columns)})",
                       [row[column] for column in columns])
    if version >= 9 and db.execute("""SELECT 1 FROM device_hardware h
        LEFT JOIN device_entities d ON d.id=h.device LEFT JOIN device_entities o ON o.id=h.original_device
        WHERE (h.device IS NOT NULL AND (h.kind<>d.kind OR h.kind<>o.kind))
        UNION ALL SELECT 1 FROM device_history h JOIN device_hardware m ON m.id=h.hardware
        WHERE h.reader=1 AND (h.scope<>'keyboard' OR m.kind<>'keyboard')
        UNION ALL SELECT 1 FROM device_evidence e
        LEFT JOIN device_history h USING(scope,source) LEFT JOIN device_hardware m ON m.id=h.hardware
        JOIN device_hardware target ON target.id=e.hardware
        WHERE m.legacy IS NOT 1 OR target.legacy=1 LIMIT 1""").fetchone():
        raise ValueError("Invalid device backup relationships")
    # A restored archive cannot establish current physical presence.
    db.execute("UPDATE device_connections SET present=0,uncertain=1")
    db.execute("UPDATE device_hardware SET present=0")
    db.execute("UPDATE device_history SET reader=0")
