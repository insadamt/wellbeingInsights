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
        print("PASS: QML daemon → Python → SQLite; duplicate import stays 900s; source reset retains 900s and adds 120s")


if __name__ == "__main__":
    main()
