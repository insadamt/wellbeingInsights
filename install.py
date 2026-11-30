#!/usr/bin/env python3
"""Install the GitHub plugin and its optional XDG launcher using Git, DMS and Python's standard library."""

import argparse
import datetime as dt
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

REPOSITORY = "https://github.com/insadamt/wellbeingInsights.git"
PLUGIN_ID = "wellbeingInsights"
LAUNCHER = "dms-wellbeing-insights.desktop"


def run(*arguments):
    return subprocess.run(arguments, text=True, capture_output=True, check=True).stdout.strip()


def check_dependencies():
    version = re.search(r"\bv?(\d+)\.(\d+)\.(\d+)\b", run("dms", "version"))
    if not version or tuple(map(int, version.groups())) < (2, 1, 2):
        raise ValueError("Digital Activity requires DMS 2.1.2 or newer")
    if sys.version_info < (3, 10):
        raise ValueError("Digital Activity requires Python 3.10 or newer")
    try:
        import sqlite3
    except ImportError as error:
        raise ValueError("Digital Activity requires Python's sqlite3 module") from error
    run("git", "--version")


def check_plugin(destination):
    manifest = json.loads((destination / "plugin.json").read_text(encoding="utf-8"))
    if manifest.get("id") != PLUGIN_ID:
        raise ValueError(f"Expected {PLUGIN_ID} in {destination}")


def install(destination):
    destination = Path(destination).expanduser().absolute()
    if destination.is_symlink():
        raise ValueError("Choose a plugin directory without a symbolic link")
    if destination.exists():
        check_plugin(destination)
        if (destination / ".git").exists():
            # Preserve any configured origin, branch, and local work. DMS owns Git updates.
            return None
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".digital-activity-", dir=destination.parent) as folder:
        stage = Path(folder) / PLUGIN_ID
        run("git", "clone", REPOSITORY, str(stage))
        check_plugin(stage)
        previous = None
        if destination.exists():
            stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%S%f")
            previous = destination.with_name(f".{destination.name}-before-install-{stamp}")
            destination.rename(previous)
        try:
            stage.rename(destination)
        except OSError:
            if previous:
                previous.rename(destination)
            raise
    return previous


def install_launcher(destination, launcher):
    executable = str(destination / "launch-wellbeing")
    # The desktop spec applies string escaping before Exec argument quoting.
    def desktop_string(value):
        return value.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")

    escaped = re.sub(r'(["`$\\])', r'\\\1', executable).replace("%", "%%")
    command = desktop_string('"' + escaped + '"')
    source = Path(__file__).resolve().parent / "digital-wellbeing.desktop"
    template = source.read_text(encoding="utf-8")
    launcher.parent.mkdir(parents=True, exist_ok=True)
    temporary = launcher.with_suffix(".desktop.tmp")
    try:
        temporary.write_text(
            template.replace("@WELLBEING_LAUNCHER@", command).replace("@WELLBEING_TRY_EXEC@", desktop_string(executable)),
            encoding="utf-8",
        )
        temporary.replace(launcher)
    finally:
        temporary.unlink(missing_ok=True)


def main():
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--destination", type=Path, default=config / "dms/plugins" / PLUGIN_ID)
    launcher_options = parser.add_mutually_exclusive_group()
    launcher_options.add_argument("--no-launcher", action="store_true", help="Skip creating the desktop launcher")
    launcher_options.add_argument("--remove-launcher", action="store_true", help="Remove only the desktop launcher")
    args = parser.parse_args()
    launcher = data / "applications" / LAUNCHER
    try:
        if args.remove_launcher:
            launcher.unlink(missing_ok=True)
            return
        check_dependencies()
        destination = args.destination.expanduser().absolute()
        previous = install(destination)
        if not args.no_launcher:
            install_launcher(destination, launcher)
            print(f"Launcher: {launcher}")
        print(f"Plugin directory: {destination}")
        if previous:
            print(f"Previous plugin files: {previous}")
        print("Scan for and enable Digital Activity in DMS Settings → Plugins.")
    except subprocess.CalledProcessError as error:
        parser.exit(1, (error.stderr.strip() or f"{error.cmd[0]} failed") + "\n")
    except (OSError, ValueError) as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
