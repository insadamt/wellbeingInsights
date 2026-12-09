"""Exercise AI Activity through the normal Digital Activity window with invented agent logs.

Why: the importer companion, the archive helper and every AI page must work together
from the real entry point. HOME points at synthetic Codex and Claude Code homes built by
tests/ai_fixtures.py, and all state lives in a temporary folder, so no real agent log
or live archive is touched. Expected totals come from the helper on a separate copy of
the same logs; the counting itself is covered by the Python tests. Depends on the DMS
and shared-widget sources and on the `qs` binary.
"""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from check_startup_ui import prepare_imports

PLUGIN = Path(__file__).resolve().parents[1]

EXPECT = """
import json, sys
sys.path.insert(0, "helper")
import ai_import
from ai_reports import query
from store import archive_path, connect
with connect(archive_path()) as db:
    ai_import.run(db, sys.argv[1])
    report = query(db, {"view": "overview", "kind": "all", "today": sys.argv[2]})
print(json.dumps({key: report["current"][key] for key in ("sessions", "prompts", "responses", "responses_derived", "cost")}
                 | {"tokens": report["current"]["tokens"]["total"], "models": len(report["models"])}))
"""


def build_home(home):
    sys.path.insert(0, str(PLUGIN))
    from tests import ai_fixtures as fx
    codex = fx.build_codex(home)
    writer = fx.build_catalog(codex)
    writer.rollback()
    writer.close()
    fx.build_claude(home)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dms-source", type=Path, required=True)
    parser.add_argument("--common-source", type=Path, required=True)
    parser.add_argument("--verbose", action="store_true", help="print plugin warnings from the shell log")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="da-ai-") as folder:
        root = Path(folder)
        prepare_imports(root, PLUGIN, args.dms_source, args.common_source)
        shutil.copyfile(PLUGIN / "tests/fixtures/ai_ui.qml", root / "shell.qml")
        # The shared harness stubs the importer; this check runs the real one.
        shutil.copyfile(PLUGIN / "helper/ai_import.py", root / "Plugin/helper/ai_import.py")
        (root / "Plugin/helper/network_client.py").write_text("import time\ntime.sleep(60)\n")
        # The window opens on an empty home; the fixture copies these logs in after checking the empty state.
        build_home(root / "fixture-home")
        (root / "home").mkdir(mode=0o700)
        env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "QSG_RHI_BACKEND": "software", "TZ": "UTC",
               "HOME": str(root / "home"), "AI_UI_FIXTURE_HOME": str(root / "fixture-home")}
        for name in ("runtime", "state", "config", "cache", "expect"):
            (root / name).mkdir(mode=0o700)
            if name != "expect":
                env["XDG_" + name.upper() + ("_DIR" if name == "runtime" else "_HOME")] = str(root / name)
        env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        env.pop("WAYLAND_DISPLAY", None)
        # The weekly fixture's previous week ends on Sunday 29 November, so pin a Monday week start.
        (root / "config/dms").mkdir(parents=True)
        (root / "config/dms/settings.json").write_text('{"firstDayOfWeek": 1}')
        today = subprocess.run(["date", "+%F"], env=env, capture_output=True, text=True, check=True).stdout.strip()
        expected = subprocess.run(["python3", "-c", EXPECT, str(root / "fixture-home"), today], cwd=PLUGIN, capture_output=True, text=True,
                                  check=True, env={**env, "XDG_STATE_HOME": str(root / "expect")}).stdout
        env["AI_UI_EXPECT"] = expected.strip()
        result = subprocess.run(["qs", "--no-color", "-p", str(root)], env=env, text=True, capture_output=True, timeout=40)
        log = result.stdout + result.stderr
        if args.verbose:
            print("\n".join(line for line in log.splitlines() if "Plugin/" in line or "AI_UI" in line))
        errors = [line for line in log.splitlines() if ("@Plugin/" in line or "AI_UI" in line)
                  and any(term in line for term in ("FAIL", "TypeError", "ReferenceError", "Binding loop",
                                                    "Cannot assign", "Unable to assign", "Unexpected token", "Recursive rearrange"))]
        if result.returncode or "AI_UI_PASS" not in log or errors:
            raise RuntimeError(f"AI UI check exited {result.returncode}\n{log[-10000:]}")
        print("PASS: AI tab, import on open, empty and loaded states, filters, red/green comparisons, calculated and unreported values,"
              " estimated API cost (zero, lower bound, unpriced, range, rates), agents and import status, model detail, accounts,"
              " assignment, bill presets, VAT on/off and unchanged re-save, overlap error, deletion keeps usage, narrow layout")
        print("Expected:", json.dumps(json.loads(expected)))


if __name__ == "__main__":
    main()
