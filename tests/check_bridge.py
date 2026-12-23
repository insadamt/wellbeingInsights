"""Run an isolated offscreen Quickshell bridge check; requires qs and never loads the user's shell."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def check(fixture, pass_marker, timeout):
    root = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="wellbeing-bridge-") as folder:
        temp = Path(folder)
        for name in ("Common", "Services"):
            shutil.copytree(root / "tests/fixtures/qs" / name, temp / name)
        (temp / "plugin").mkdir()
        for name in ("InsightsDaemon.qml", "Format.js"):
            shutil.copy2(root / name, temp / "plugin" / name)
        (temp / "plugin/ui/v2_0_0_dev_41").mkdir(parents=True)
        for name in ("TodayCache.js", "ScreenTime.js", "Comparison.js", "Presentation.js", "ActivityBatch.qml", "ActivitySource.qml", "ActivityTracker.qml", "HelperQueue.qml", "ScreenTimeSync.qml", "WindowHost.qml", "Preferences.qml", "KeyboardCollector.qml", "ScreenCollector.qml", "NetworkCollector.qml", "AiCollector.qml"):
            shutil.copy2(root / "ui/v2_0_0_dev_41" / name, temp / "plugin/ui/v2_0_0_dev_41" / name)
        shutil.copy2(root / "tests/fixtures/window_stub.qml", temp / "plugin/ui/v2_0_0_dev_41/InsightsWindow.qml")
        (temp / "plugin/ui/v2_0_0_dev_41/CatalogCapture.qml").write_text('import QtQuick\nItem {property var controller;function refresh(){} function consume(result,token){}}')
        shutil.copytree(root / "helper", temp / "plugin/helper", ignore=shutil.ignore_patterns("__pycache__"))
        # Bridge checks never read the developer's agent logs.
        (temp / "plugin/helper/ai_import.py").write_text("print('{\"changed_files\": 0}', flush=True)\n")
        if fixture == "keyboard_shell":
            shutil.copy2(root / "tests/fixtures/keyboard_client.py", temp / "plugin/helper/keyboard_client.py")
        if fixture == "queue_shell":
            shutil.copy2(root / "tests/fixtures/queue_helper.py", temp / "plugin/helper/queue_helper.py")
        template = (root / f"tests/fixtures/{fixture}.qml").read_text()
        (temp / "shell.qml").write_text(template.replace("PLUGIN_DIRECTORY", "./plugin"))
        for name in ("state", "cache", "config", "runtime"):
            (temp / name).mkdir(mode=0o700)
        # An empty home: the app imports the AI logs it finds there, and a check must not read or wait for real ones.
        (temp / "home").mkdir()
        env = {**os.environ, "HOME": str(temp / "home"), "QT_QPA_PLATFORM": "offscreen", "QSG_RHI_BACKEND": "software",
               "XDG_STATE_HOME": str(temp / "state"), "XDG_CACHE_HOME": str(temp / "cache"),
               "XDG_CONFIG_HOME": str(temp / "config"), "XDG_RUNTIME_DIR": str(temp / "runtime")}
        env.pop("WAYLAND_DISPLAY", None)
        env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        result = subprocess.run(["qs", "--no-color", "-p", str(temp)], env=env,
                                text=True, capture_output=True, timeout=timeout)
        log = result.stdout + result.stderr
        if result.returncode or pass_marker not in log:
            raise RuntimeError(f"Quickshell exited {result.returncode}:\n{log}")
        if fixture == "keyboard_shell":
            if (temp / "cache/collector-interval").read_text() != "1":
                raise RuntimeError("Keyboard interval was not delivered to the collector")
            saved = json.loads((temp / "state/keyboard.json").read_text())
            if sum(row[-1] for row in saved["keyboard"]["keyboard_counts"]) != 8:
                raise RuntimeError("Backup did not wait for the last acknowledged keyboard batch")


def main():
    check("queue_shell", "QUEUE_PASS", 20)
    print("PASS: helper order, replaced and background tasks, work that goes first, a task that is dropped, and helpers that die, babble or hang")

    check("daemon_shell", "BRIDGE_PASS", 35)
    print("PASS: daemon/Python/SQLite imports, resets and app query; synchronous Today cache, token fan-out, query coalescing, refresh failure, midnight, offline archive, distinct action queue keys and scoped success/failure")

    check("sync_shell", "SYNC_PASS", 30)
    print("PASS: changed/duplicate updates, serialized busy helper, reconnect after missed updates, and previous-day catch-up at midnight")

    check("keyboard_shell", "KEYBOARD_PASS", 15)
    print("PASS: default keyboard lease, duplicate acknowledgment, lock/resume, backup barrier, clear, opt-out, and pointing hotplug/status")


if __name__ == "__main__":
    main()
