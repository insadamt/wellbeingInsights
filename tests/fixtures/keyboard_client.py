"""Test-only aggregate producer that drives DMS lock and archive control without input hardware."""

import datetime as dt
import json
import os
from pathlib import Path
import sys

session = Path(os.environ["XDG_CACHE_HOME"]) / "collector-started"
original = not session.exists()
session.touch()
count = 5
MOUSE = {"id": "d" * 64, "name": "Mouse", "kind": "mouse"}
TOUCHPAD = {"id": "e" * 64, "name": "Touchpad", "kind": "touchpad"}


def emit(message):
    print(json.dumps(message), flush=True)


def batch(sequence, count):
    emit({"type": "batch", "sequence": sequence, "devices": [
        {"id": "b" * 64, "name": "Keyboard", "hours": [
            {"date": dt.date.today().isoformat(), "hour": 12, "utc_offset": 0, "counts": {"30": count}}
        ]}
    ]})


def status(devices):
    emit({"type": "status", "state": "tracking", "connected": ["b" * 64], "pointing": devices,
          "observed_at": dt.datetime.now(dt.timezone.utc).isoformat(),
          "connections": [{"id": item["id"], "parent": "f" * 64, "name": item["name"],
                           "transport": "usb", "interfaces": [{"scope": "pointing", "source": item["id"],
                            "name": item["name"], "kind": item["kind"]}]} for item in devices]})


emit({"type": "hello", "version": 3, "session": ("a" if original else "c") * 32})
status([MOUSE, TOUCHPAD])
if original:
    batch(1, count)

for line in sys.stdin:
    request = json.loads(line)
    if request["type"] == "set_interval":
        (Path(os.environ["XDG_CACHE_HOME"]) / "collector-interval").write_text(str(request["seconds"]))
        if original and request["seconds"] == 1:
            status([TOUCHPAD])
    elif request["type"] == "ack":
        if request["sequence"] == 1 and count == 5:
            count = 0
            batch(1, 5)
        if request["sequence"] == 2:
            emit({"type": "barrier"})
    elif request["type"] == "suspend":
        emit({"type": "status", "state": "suspended", "pointing": None})
    elif request["type"] == "resume":
        status([MOUSE, TOUCHPAD])
    elif request["type"] == "barrier":
        if original and count == 0:
            count = 3
            batch(2, count)
        else:
            emit({"type": "barrier"})
