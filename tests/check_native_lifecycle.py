"""Exercise DMS Git install, update, and removal in a temporary profile and local repository."""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def run(command, env=None, payload=None):
    result = subprocess.run(command, check=False, text=True, input=payload,
                            capture_output=True, env=env)
    if result.returncode:
        raise RuntimeError(f"{command[0]} exited {result.returncode}\n{result.stdout}{result.stderr}")
    return result.stdout.strip()


def paths(root):
    return set(run(["git", "-C", str(root), "ls-files", "-c", "-o", "--exclude-standard", "-z"]).split("\0")) - {""}


def exercise(root, zone, baseline):
    remote = zone / "remote"
    remote.mkdir()
    subprocess.run(["git", "-C", str(root), "archive", "-o", str(zone / "baseline.tar"), baseline], check=True)
    subprocess.run(["tar", "-xf", str(zone / "baseline.tar"), "-C", str(remote)], check=True)
    git = ["git", "-C", str(remote)]
    identity = ["-c", "user.name=Digital Activity Test", "-c", "user.email=digital-activity@example.invalid"]
    run([*git, "init", "-q", "-b", "master"])
    run([*git, "add", "."])
    run([*git, *identity, "commit", "-qm", "Dashboard baseline"])
    revision = run([*git, "rev-parse", "HEAD"])
    env = dict(os.environ)
    for key in ("CONFIG", "STATE", "DATA", "CACHE", "RUNTIME"):
        path = zone / key.lower()
        path.mkdir(mode=0o700)
        env[f"XDG_{key}" + ("_HOME" if key != "RUNTIME" else "_DIR")] = str(path)
    lock = zone / "plugins.lock.json"
    lock.write_text(json.dumps({"lockfileVersion": 1, "plugins": {
        "wellbeingInsights": {"repo": remote.as_uri(), "commit": revision}}}))
    print(run(["dms", "plugins", "restore", str(lock)], env))
    installed = zone / "config/dms/plugins/wellbeingInsights"
    assert (installed / ".git").is_dir()
    assert json.loads((installed / "plugin.json").read_text())["version"] == "1.1.0"
    run(["python3", str(installed / "install.py")], env)
    desktop_entry = zone / "data/applications/dms-wellbeing-insights.desktop"
    launcher = next(line.partition("=")[2] for line in desktop_entry.read_text().splitlines() if line.startswith("TryExec="))
    assert os.access(launcher, os.X_OK)
    helper = ["python3", str(installed / "helper/main.py")]
    today = "2026-11-30"
    run(helper, env, json.dumps({"operation": "ingest", "today": today,
                                 "days": [{"date": today, "active": 42, "apps": {"fixture.desktop": 39}}]}))
    local = {name for name in paths(root) if (root / name).is_file()}
    for name in paths(remote) - local:
        (remote / name).unlink(missing_ok=True)
    for name in local:
        target = remote / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(root / name, target)
    run([*git, "add", "-A"])
    run([*git, *identity, "commit", "-qm", "Keyboard v2 development"])
    print(run(["dms", "plugins", "update", "wellbeingInsights", "--check"], env))
    print(run(["dms", "plugins", "update", "wellbeingInsights"], env))
    assert json.loads((installed / "plugin.json").read_text())["version"] == "2.0.0-dev.41"
    report = json.loads(run(helper, env, json.dumps({"operation": "query", "today": today})))
    assert report["result"]["current"]["total"] == 42
    archive = zone / "state/dms/plugins/wellbeingInsights/archive.sqlite3"
    saved = archive.read_bytes()
    print(run(["dms", "plugins", "uninstall", "wellbeingInsights"], env))
    assert not installed.exists() and not os.access(launcher, os.X_OK) and archive.read_bytes() == saved


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", default="1ddca80")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="digital-activity-native-") as folder:
        exercise(Path(__file__).resolve().parents[1], Path(folder), args.baseline)
    print("PASS: native lockfile install, update, v3 migration, uninstall, archive retention, and launcher visibility")


if __name__ == "__main__":
    main()
