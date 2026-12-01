"""Round-trip approved device assignments and observed timing through validated archive candidates."""

from device_registry import kind
from device_store import integer, name, opaque
from device_presence import timestamp

COLUMNS = {
    "device_entities": ("id", "name", "kind"),
    "device_links": ("scope", "source", "device"),
    "device_connections": ("id", "name", "transport", "parent", "present", "detected_since", "last_connected", "last_seen", "uncertain", "user_transport"),
    "device_legacy_sources": ("source", "claimed"),
    "device_interfaces": ("connection", "scope", "source", "name", "kind"),
}


def backup_data(db):
    return {table: [dict(row) for row in db.execute(f"SELECT * FROM {table}")] for table in COLUMNS}


def restore(db, data):
    if not isinstance(data, dict) or set(data) != set(COLUMNS):
        raise ValueError("Invalid device backup")
    for table, columns in COLUMNS.items():
        if not isinstance(data[table], list):
            raise ValueError("Invalid device backup rows")
        for row in data[table]:
            if not isinstance(row, dict) or set(row) != set(columns):
                raise ValueError("Invalid device backup fields")
            for key, value in row.items():
                if key in ("id", "source", "device", "connection", "parent"):
                    opaque(value)
                elif key == "name":
                    name(value, device_name="device")
                elif key == "kind":
                    kind(value)
                elif key == "scope" and value not in ("keyboard", "pointing"):
                    raise ValueError("Invalid source scope")
                elif key == "user_transport" and value not in ("", "usb", "dongle"):
                    raise ValueError("Invalid connection mode")
                elif key == "transport" and value not in ("usb", "bluetooth", "internal"):
                    raise ValueError("Invalid transport")
                elif key in ("present", "uncertain", "claimed"):
                    integer(value, 0, 1)
                elif key in ("detected_since", "last_connected", "last_seen") and value is not None:
                    timestamp(value)
            db.execute(f"INSERT INTO {table}({','.join(columns)}) VALUES({','.join('?' for _ in columns)})",
                       [row[column] for column in columns])
    # A restored archive cannot establish current physical presence.
    db.execute("UPDATE device_connections SET present=0,uncertain=1")
