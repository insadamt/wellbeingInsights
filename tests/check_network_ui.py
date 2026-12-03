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
    save(1, b"Fixture Home", 40, 20)
    save(2, b"Fixture Work", 70, 30)
    save(3, b"Fixture Work", 100, 50)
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
        env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "QSG_RHI_BACKEND": "software",
               "PYTHONPATH": str(plugin / "helper")}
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
                                                    "Cannot assign", "Unable to assign", "Unexpected token"))]
        if result.returncode or "NETWORK_UI_PASS" not in log or errors:
            raise RuntimeError(f"Network UI check exited {result.returncode}\n{log[-10000:]}")
        print("PASS: Network navigation, period selection, virtual interface rows, group editor, scoped history and return to Wellbeing")


if __name__ == "__main__":
    main()
