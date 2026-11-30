"""Run an isolated offscreen Quickshell bridge check; requires qs and never loads the user's shell."""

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
        (temp / "plugin/ui/v1_1_4").mkdir(parents=True)
        for name in ("TodayCache.js", "ScreenTime.js", "ActivityBatch.qml", "ActivitySource.qml", "ActivityTracker.qml"):
            shutil.copy2(root / "ui/v1_1_4" / name, temp / "plugin/ui/v1_1_4" / name)
        shutil.copy2(root / "tests/fixtures/window_stub.qml", temp / "plugin/ui/v1_1_4/InsightsWindow.qml")
        (temp / "plugin/ui/v1_1_4/CatalogCapture.qml").write_text('import QtQuick\nItem {property var controller;function refresh(){} function consume(result,token){}}')
        shutil.copytree(root / "helper", temp / "plugin/helper", ignore=shutil.ignore_patterns("__pycache__"))
        template = (root / f"tests/fixtures/{fixture}.qml").read_text()
        (temp / "shell.qml").write_text(template.replace("PLUGIN_DIRECTORY", "./plugin"))
        for name in ("state", "cache", "config", "runtime"):
            (temp / name).mkdir(mode=0o700)
        env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "QSG_RHI_BACKEND": "software",
               "XDG_STATE_HOME": str(temp / "state"), "XDG_CACHE_HOME": str(temp / "cache"),
               "XDG_CONFIG_HOME": str(temp / "config"), "XDG_RUNTIME_DIR": str(temp / "runtime")}
        result = subprocess.run(["qs", "--no-color", "-p", str(temp)], env=env,
                                text=True, capture_output=True, timeout=timeout)
        log = result.stdout + result.stderr
        if result.returncode or pass_marker not in log:
            raise RuntimeError(f"Quickshell exited {result.returncode}:\n{log}")


def main():
    check("daemon_shell", "BRIDGE_PASS", 35)
    print("PASS: daemon/Python/SQLite imports, resets and app query; synchronous Today cache, token fan-out, query coalescing, refresh failure, midnight, offline archive, distinct action queue keys and scoped success/failure")

    check("sync_shell", "SYNC_PASS", 30)
    print("PASS: changed/duplicate updates, serialized busy helper, reconnect after missed updates, and previous-day catch-up at midnight")


if __name__ == "__main__":
    main()
