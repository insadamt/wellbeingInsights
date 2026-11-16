#!/usr/bin/env python3
"""Install runtime plugin files atomically; depends on Python std lib and an existing DMS installation."""

import argparse
import datetime as dt
import os
from pathlib import Path
import shutil
import tempfile

RUNTIME_FILES = ("plugin.json", "Format.js", "InsightsDaemon.qml", "InsightsTab.qml",
                 "InsightsCard.qml", "InsightsSettings.qml", "ui/v0_3_0/MetricTile.qml", "ui/v0_3_0/UsageChart.qml",
                 "ui/v0_3_0/DeltaBadge.qml", "ui/v0_3_0/AppUsageRow.qml", "ui/v0_3_0/PeriodNavigation.qml", "ui/v0_3_0/Presentation.js", "ui/v0_3_0/Curve.js")


def install(destination):
    source = Path(__file__).resolve().parent
    destination = Path(destination).expanduser().resolve()
    if destination == source or source in destination.parents or destination in source.parents:
        raise ValueError("Install outside the source directory")
    destination.parent.mkdir(parents=True, exist_ok=True)
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%S%f")
    previous = destination.with_name(f".{destination.name}-before-install-{stamp}")
    stage = Path(tempfile.mkdtemp(prefix=".wellbeing-install-", dir=destination.parent))
    moved_previous = False
    try:
        for name in RUNTIME_FILES:
            (stage / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source / name, stage / name)
        shutil.copytree(source / "helper", stage / "helper", ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        if destination.exists():
            destination.rename(previous)
            moved_previous = True
        try:
            stage.rename(destination)
        except Exception:
            if moved_previous:
                previous.rename(destination)
            raise
    finally:
        if stage.exists():
            shutil.rmtree(stage)
    return previous if moved_previous else None


def main():
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--destination", type=Path, default=config / "dms/plugins/wellbeingInsights")
    args = parser.parse_args()
    previous = install(args.destination)
    print(f"Installed: {args.destination}")
    if previous:
        print(f"Previous plugin files: {previous}")
    print("Enable Digital Wellbeing Insights in DMS Settings → Plugins. Usage archives are unchanged.")


if __name__ == "__main__":
    main()
