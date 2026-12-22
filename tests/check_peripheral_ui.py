"""Exercise the keyboard, pointing and screen pages in an isolated Digital Activity window and the real archive helper."""

import argparse
import datetime as dt
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from check_startup_ui import prepare_imports


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dms-source", type=Path, required=True)
    parser.add_argument("--common-source", type=Path, required=True)
    options = parser.parse_args()
    plugin = Path(__file__).resolve().parents[1]

    with tempfile.TemporaryDirectory(prefix="da-peripheral-") as folder:
        root = Path(folder)
        prepare_imports(root, plugin, options.dms_source, options.common_source)
        shutil.copyfile(plugin / "tests/fixtures/peripheral_ui.qml", root / "shell.qml")
        # An empty home: the app imports the AI logs it finds there, and a check must not read or wait for real ones.
        (root / "home").mkdir()
        env = {**os.environ, "HOME": str(root / "home"), "QT_QPA_PLATFORM": "offscreen", "QSG_RHI_BACKEND": "software", "DIGITAL_ACTIVITY_NOW_HOUR": "23"}
        for name in ("runtime", "state", "config", "cache"):
            (root / name).mkdir(mode=0o700)
            env["XDG_" + name.upper() + ("_DIR" if name == "runtime" else "_HOME")] = str(root / name)
        env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        env.pop("WAYLAND_DISPLAY", None)
        env["PYTHONPATH"] = str(plugin / "helper")
        env["FIXTURE_DATE"] = dt.date.today().isoformat()
        subprocess.run(["python3", "-c", SEED], env=env, text=True, check=True)
        result = subprocess.run(["qs", "--no-color", "-p", str(root)], env=env,
                                text=True, capture_output=True, timeout=20)
        log = result.stdout + result.stderr
        errors = [line for line in log.splitlines() if ("@Plugin/" in line or "PERIPHERAL_UI" in line)
                  and any(term in line for term in ("FAIL", "TypeError", "ReferenceError", "Binding loop", "Cannot assign"))]
        if result.returncode or "PERIPHERAL_UI_PASS" not in log or errors:
            raise RuntimeError(f"Offscreen shell exited {result.returncode}\n{log[-9000:]}")
        print("PASS: screen figures and map, paused notice, every mouse button, DPI correction, missing keys")


SEED = """from main import execute
from store import connect, archive_path
from screen_activity import METRICS
import os, time

db = connect(archive_path())
today = os.environ['FIXTURE_DATE']
lease = '1' * 32
hardware = '2' * 64
mouse = '3' * 64
first = '4' * 64
def request(operation, **fields):
    return execute(db, {'operation': operation, 'session': lease, 'today': today, **fields})
request('device_observe', sequence=1, observed_at=today+'T15:00:00+00:00', connections=[
    dict(id=hardware, name='Fixture mouse', kind='mouse', transport='usb', sources=[], previous=[], pointing_sources=[mouse])])
request('device_add', hardware=hardware, name='Fixture mouse')
request('keyboard_begin')
request('keyboard_record', sequence=1, devices=[], pointing=[
    dict(id=mouse, name='Fixture mouse', kind='mouse', hours=[
        dict(date=today, hour=15, utc_offset=0, buttons={'272': 2, '284': 1}, doubles=1,
             counts=800, distance_observed=True, contact_mm=0, scroll=[1, 0, 0, 0], active_ms=5200, sessions={'1': 5200})])])
screen = dict(id=first, name='Fixture screen', connector='HDMI-1', width=1920, height=1080, mm_width=500,
              mm_height=300, refresh=120, scale=1.5, transform=1, on=True, mirror=False, geometry_observed=True)
counts = dict(clicks=1, pixels=50, metres=0.02, connected_ms=3000, on_ms=3000, focused_ms=2000,
              interactive_ms=3000, dimensioned_ms=3000, active_ms=2000, cursor_ms=1000)
request('screen_record', session='5'*32, sequence=1, observed_at=time.time(), available=True,
        devices=[screen], present=[first], hours=[[first, today, 15, 0, *(counts.get(key, 0) for key in METRICS)]],
        grid=[[first, today, 20, 1, 50, 1000]])
db.close()
"""


if __name__ == "__main__":
    main()
