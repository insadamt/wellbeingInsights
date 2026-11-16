"""Run an isolated offscreen Quickshell bridge check; requires qs and never loads the user's shell."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    root = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="wellbeing-bridge-") as folder:
        temp = Path(folder)
        for name in ("Common", "Services"):
            shutil.copytree(root / "tests/fixtures/qs" / name, temp / name)
        (temp / "plugin").mkdir()
        for name in ("InsightsDaemon.qml", "Format.js"):
            shutil.copy2(root / name, temp / "plugin" / name)
        (temp / "plugin/ui/v0_8_2").mkdir(parents=True)
        shutil.copy2(root / "ui/v0_8_2/TodayCache.js", temp / "plugin/ui/v0_8_2/TodayCache.js")
        shutil.copy2(root / "tests/fixtures/window_stub.qml", temp / "plugin/ui/v0_8_2/InsightsWindow.qml")
        (temp / "plugin/ui/v0_8_2/CatalogCapture.qml").write_text('import QtQuick\nItem {property var controller;function refresh(){} function consume(result,token){}}')
        shutil.copytree(root / "helper", temp / "plugin/helper", ignore=shutil.ignore_patterns("__pycache__"))
        template = (root / "tests/fixtures/daemon_shell.qml").read_text()
        (temp / "shell.qml").write_text(template.replace("PLUGIN_DIRECTORY", "./plugin"))
        for name in ("state", "cache", "config", "runtime"):
            (temp / name).mkdir(mode=0o700)
        env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "QSG_RHI_BACKEND": "software",
               "XDG_STATE_HOME": str(temp / "state"), "XDG_CACHE_HOME": str(temp / "cache"),
               "XDG_CONFIG_HOME": str(temp / "config"), "XDG_RUNTIME_DIR": str(temp / "runtime")}
        result = subprocess.run(["qs", "--no-color", "-p", str(temp)], env=env,
                                text=True, capture_output=True, timeout=25)
        log = result.stdout + result.stderr
        if result.returncode or "BRIDGE_PASS" not in log:
            raise RuntimeError(f"Quickshell exited {result.returncode}:\n{log}")
        print("PASS: daemon/Python/SQLite imports, resets and app query; synchronous Today cache, token fan-out, query coalescing, refresh failure, midnight, offline archive, distinct action queue keys and scoped success/failure")


if __name__ == "__main__":
    main()
