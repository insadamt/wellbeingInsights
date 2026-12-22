"""Exercise Network through an isolated Digital Activity window and the real archive helper."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from check_startup_ui import prepare_imports

SEED = """
from dataclasses import replace
from datetime import date, timedelta
from network_linux import Association, Link
from network_record import InterfaceSample, Recorder, Stamp
from store import archive_path, connect

with connect(archive_path()) as db:
    stamp = Stamp.now()
    recorder = Recorder(db)
    wifi = Link(2, "wlan-fixture", "wifi", "fixture-wifi", True, True, (0, 0))
    vpn = Link(3, "vpn-fixture", "wireguard", "fixture-vpn", False, True, (0, 0))
    def save(step, ssid, rx, tx):
        offset = (step - 3) * 1000
        recorder.sample(replace(stamp, wall=stamp.wall+offset, steady=stamp.steady+offset), {
            2: InterfaceSample(replace(wifi, counters=(rx, tx)), Association(ssid, None), connected=step in (0, 2)),
            3: InterfaceSample(replace(vpn, counters=(rx * 2, tx * 2))),
        })
    save(0, b"Fixture Home", 0, 0)
    save(1, b"Fixture Home", 40, 15)
    save(2, "شبكة العمل".encode(), 70, 25)
    save(3, "شبكة العمل".encode(), 100, 50)
    # Recorded long enough ago that last week counts as recorded in full.
    db.execute("INSERT INTO network_interface_hours SELECT id,?,12,1,1 FROM network_interfaces WHERE name='wlan-fixture'",
               (str(date.fromisoformat(stamp.day) - timedelta(days=40)),))
    prior = str(date.fromisoformat(stamp.day) - timedelta(days=7))
    db.execute("INSERT INTO network_interface_hours SELECT id,?,12,80,100 FROM network_interfaces WHERE name='wlan-fixture'", (prior,))
    db.execute("INSERT INTO network_session_days SELECT s.id,?,1000,20,50 FROM network_sessions s JOIN network_names n ON s.network_id=n.id WHERE n.name='Fixture Home'", (prior,))
    db.execute("INSERT INTO network_session_days SELECT s.id,?,1000,60,10 FROM network_sessions s JOIN network_names n ON s.network_id=n.id WHERE n.name=?", (prior, "شبكة العمل"))
"""


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dms-source", type=Path, required=True)
    parser.add_argument("--common-source", type=Path, required=True)
    args = parser.parse_args()
    plugin = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="da-network-") as folder:
        root = Path(folder)
        prepare_imports(root, plugin, args.dms_source, args.common_source)
        shutil.copyfile(plugin / "tests/fixtures/network_ui.qml", root / "shell.qml")
        # Keep deterministic seeded link data and use the actual QML companion lifecycle.
        (root / "Plugin/helper/network_client.py").write_text("import time\nprint('sample', flush=True)\ntime.sleep(30)\n")
        # An empty home: the app imports the AI logs it finds there, and a check must not read or wait for real ones.
        (root / "home").mkdir()
        env = {**os.environ, "HOME": str(root / "home"), "QT_QPA_PLATFORM": "offscreen", "QSG_RHI_BACKEND": "software",
               "PYTHONPATH": str(plugin / "helper"), "DIGITAL_ACTIVITY_NOW_HOUR": "23"}
        for name in ("runtime", "state", "config", "cache"):
            (root / name).mkdir(mode=0o700)
            env["XDG_" + name.upper() + ("_DIR" if name == "runtime" else "_HOME")] = str(root / name)
        env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        env.pop("WAYLAND_DISPLAY", None)
        subprocess.run(["python3", "-c", SEED], env=env, check=True)
        result = subprocess.run(["qs", "--no-color", "-p", str(root)], env=env, text=True,
                                capture_output=True, timeout=25)
        log = result.stdout + result.stderr
        errors = [line for line in log.splitlines() if ("@Plugin/" in line or "NETWORK_UI" in line)
                  and any(term in line for term in ("FAIL", "TypeError", "ReferenceError", "Binding loop",
                                                    "Cannot assign", "Unable to assign", "Unexpected token", "Recursive rearrange"))]
        if result.returncode or "NETWORK_UI_PASS" not in log or errors:
            raise RuntimeError(f"Network UI check exited {result.returncode}\n{log[-10000:]}")
        print("PASS: totals without the VPN, chart directions, interfaces, sorting, search, groups, sessions by group and by network")


if __name__ == "__main__":
    main()
