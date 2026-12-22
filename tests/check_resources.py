"""Measure 100 isolated open/close cycles and ten imports; depends on qs and the same source imports as check_startup_ui."""
import argparse
import datetime as dt
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile
import time

from check_startup_ui import prepare_imports


def memory(pid):
    path = Path(f"/proc/{pid}/smaps_rollup")
    try:
        return {line.split(":")[0]: int(line.split()[1]) for line in path.read_text().splitlines()
                if line.split(":")[0] in ("Rss", "Pss", "Anonymous")}
    except OSError:
        return {}


def process_counters(pid):
    proc = Path(f"/proc/{pid}")
    try:
        stat = (proc / "stat").read_text().rsplit(")", 1)[1].split()
        ticks = int(stat[11]) + int(stat[12])
        io = dict(line.split(": ", 1) for line in (proc / "io").read_text().splitlines())
        return {"cpu_seconds": ticks / os.sysconf("SC_CLK_TCK"),
                "write_bytes": int(io["write_bytes"])}
    except OSError:
        return {}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dms-source", type=Path, required=True)
    parser.add_argument("--common-source", type=Path, required=True)
    parser.add_argument("--plugin-source", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    source = args.plugin_source.resolve()
    with tempfile.TemporaryDirectory(prefix="wellbeing-resources-") as folder:
        root = Path(folder)
        prepare_imports(root, source, args.dms_source, args.common_source)
        (root / "shell.qml").write_text((Path(__file__).resolve().parent / "fixtures/resource_shell.qml").read_text())
        for name in ("state", "cache", "config", "runtime"):
            (root / name).mkdir(mode=0o700)
        # An empty home: the app imports the AI logs it finds there, and a check must not read or wait for real ones.
        (root / "home").mkdir()
        env = {**os.environ, "HOME": str(root / "home"), "QT_QPA_PLATFORM":"offscreen", "QSG_RHI_BACKEND":"software",
               "XDG_STATE_HOME":str(root/"state"), "XDG_CACHE_HOME":str(root/"cache"),
               "XDG_CONFIG_HOME":str(root/"config"), "XDG_RUNTIME_DIR":str(root/"runtime")}
        env.pop("WAYLAND_DISPLAY", None)
        today = dt.date.today()
        days = [{"date":str(today-dt.timedelta(days=i)), "active":3600,
                 "apps":{f"app{j}":120 for j in range(30)}} for i in range(2)]
        subprocess.run(["python3", str(source/"helper/main.py")], input=json.dumps({"operation":"ingest","today":str(today),"days":days}), env=env, capture_output=True, text=True, check=True)
        process = subprocess.Popen(["qs","--no-color","-p",str(root)], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        samples, timings, errors, counts = [], [], [], {}
        started = time.monotonic()
        for line in process.stdout:
            if "RESOURCE_SAMPLE" in line:
                cycle = int(line.split("RESOURCE_SAMPLE ",1)[1].split(" ",1)[0])
                samples.append({"cycle": cycle, "elapsed_seconds": round(time.monotonic() - started, 3),
                                "memory_kib": memory(process.pid), "process": process_counters(process.pid)})
            if "RESOURCE_TIMINGS" in line:
                timings = json.loads(line.split("RESOURCE_TIMINGS ",1)[1])
            if "RESOURCE_HELPERS" in line:
                counts = json.loads(line.split("RESOURCE_HELPERS ",1)[1])
            if any(term in line for term in ("TypeError","ReferenceError","Binding loop","RESOURCE_TIMEOUT")):
                errors.append(line.strip())
        code = process.wait(timeout=65)
        if code or len(timings)!=100 or errors:
            raise RuntimeError(f"Resource check failed: exit={code}, frames={len(timings)}, errors={errors}")
        print(json.dumps({"samples":samples,"first":timings[0],"helper_counts":counts,
                          "warm_median":{key:statistics.median(row[key] for row in timings[20:]) for key in ("ready","frame")}}, indent=2))


if __name__ == "__main__":
    main()
