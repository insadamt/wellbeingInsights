"""Walk through the app offscreen: startup, pages and period (startup_ui.qml), then everything that changes data (manage_ui.qml).

Why: these are the paths a person takes, driven by real clicks and keys against the real daemon and helper.
Every run works on its own seeded archive in a temporary folder, never on the live shell or its data.
Depends on qs and the DMS and shared-widget source trees.
"""
import argparse
import datetime as dt
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def write_file(root, name, text):
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        path.chmod(0o600)
    path.write_text(text)


def prepare_imports(root, plugin, dms, common):
    for name in ("Common", "DCommon"):
        shutil.copytree(common / name, root / name)
    # DMS services import host common JS alongside the shared widget contracts.
    host_common = dms / "Common"
    shutil.copytree(host_common, root / "Common", dirs_exist_ok=True,
                    ignore=lambda folder, names: [name for name in names
                        if (root / "Common" / Path(folder).relative_to(host_common) / name).exists()])
    shutil.copytree(dms / "Modules", root / "Modules")
    shutil.copytree(dms / "Widgets", root / "Widgets")
    shutil.copytree(dms / "Services", root / "Services")
    shutil.copytree(dms / "Modals", root / "Modals")
    for path in root.rglob("*"):
        if path.is_file():
            path.chmod(0o600)
    shutil.copyfile(dms / "Common/GridLayout.js", root / "Common/GridLayout.js")
    shutil.copytree(plugin, root / "Plugin", ignore=shutil.ignore_patterns(".*", "__pycache__", "tests", "docs", "collector"))
    for name in ("Modules/Plugins/DashTabComponent.qml", "Modules/Plugins/DashCardComponent.qml",
                 "Modules/DDash/Overview/Card.qml", "Modules/ControlCenter/Widgets/CcAppIcon.qml"):
        target = root / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(dms / name, target)
    floating = (dms / "Widgets/DFloatingWindow.qml").read_text()
    start = floating.index("    WindowBlur {")
    end = floating.index("\n    Item {", start)
    write_file(root, "Widgets/DFloatingWindow.qml", floating[:start] + floating[end:])
    additions = {
        "Theme.qml": {
            "fontWeightMedium": "readonly property int fontWeightMedium: Font.Medium",
            "function foregroundColor(": "function foregroundColor(value, floatingWindow) { return value; }",
        },
        "I18n.qml": {"function trFor(": "function trFor(pluginId, term) { return term; }"},
        "SettingsData.qml": {
            "property int firstDayOfWeek": "property int firstDayOfWeek: 1",
            "function getPluginSettingsForPlugin(": "function getPluginSettingsForPlugin(id) { return {}; }",
        },
        "Paths.qml": {"function getAppIcon(": 'function getAppIcon(id, entry) { return id === "test-live" ? "image://icon/example-icon" : ""; }'},
    }
    for name, addition in additions.items():
        path = root / "Common" / name
        text = path.read_text()
        # Preserve real shared contracts and supply only the fixture's missing host APIs.
        for marker, line in addition.items():
            if marker not in text:
                text = text.replace("Singleton {", "Singleton {\n" + line, 1)
        if name == "Paths.qml" and "function getAppIcon(appId: string, desktopEntry: var): string {" in text:
            text = text.replace("function getAppIcon(appId: string, desktopEntry: var): string {", 'function getAppIcon(appId: string, desktopEntry: var): string {\nif (appId === "test-live") return "image://icon/example-icon";', 1)
        path.write_text(text)
    prefix = 'pragma Singleton\nimport QtQuick\nimport Quickshell\nSingleton {'
    singletons = {
        "Modules/DDash/DashMetrics.qml": 'property int tabMinHeight:600;property int cardRadius:12;property int gridGap:8;property int gridRowUnit:96;property int tileValueSizeCompact:25;property int optionSheetWidth:400;function contentWidthFor(value){return 1000;}',
        "Modules/DDash/DashRegistry.qml": 'property var layouts:({});function resolvedOptions(id){return {};} function storedOptions(id, instance){return {};} function widgetLayout(id){return layouts[id] ?? null;} function setWidgetLayout(id, value){layouts=Object.assign({},layouts,{[id]:value});} function choice(key,text,def,choices){return {key:key,text:text,type:"choice",def:def,choices:choices};}',
        "Services/WellbeingService.qml": 'property bool available:false;property bool tracking:false;property int revision:0;property var today:null;property string focusedAppId:"";property var ownAppIds:[];function appName(id){return id;}',
        "Services/PopoutService.qml": 'property string lastSettingsTab: ""; function closeDankDash(){} function openSettingsWithTab(tab){lastSettingsTab=tab;}',
        "Services/IconThemeService.qml": 'property bool ready:true;property string managedTheme:"hicolor";',
        "Services/AppSearchService.qml": 'function windowIcon(appId, window) { return ""; }',
        "Services/BluetoothService.qml": 'property bool available:false;property bool enabled:false;property bool scanning:false;function deviceForNodeName(name){return null;}',
    }
    for name, body in singletons.items():
        write_file(root, name, prefix + body + "}")
    write_file(root, "Modules/ControlCenter/Widgets/CcMenu.qml", 'import QtQuick\nItem {property bool open:false;property var items:[];property var transientSurfaceTracker:null;function openAt(anchor){open=true;} function close(){open=false;}}')
    write_file(root, "Modules/ControlCenter/Widgets/CcSheetDialog.qml", 'import QtQuick\nItem {default property alias content:body.data;property bool shown:false;property var transientSurfaceTracker:null;property var backdrop:null;property int panelWidth:400;property string iconName:"";property string title:"";property string subtitle:"";property bool showScrollBar:false;function present(){shown=true;} function dismiss(){shown=false;} Item{id:body}}')
    for name in ("DMSService.qml", "IdleService.qml", "SessionService.qml", "CompositorService.qml"):
        shutil.copy2(plugin / "tests/fixtures/qs/Services" / name, root / "Services" / name)
    shutil.copy2(plugin / "tests/fixtures/startup_ui.qml", root / "shell.qml")
    shutil.copy2(plugin / "tests/fixtures/UiSteps.qml", root / "UiSteps.qml")
    # Bind the isolated QML run to the fixture inventory without opening the host collector.
    write_file(root, "Plugin/helper/keyboard_client.py", """import json
import sys

def reply(**message):
    print(json.dumps(message), flush=True)

reply(type="hello", version=4, session="a" * 32)
for line in sys.stdin:
    if json.loads(line)["type"] == "barrier":
        reply(type="barrier")
""")
    # UI checks never read the developer's agent logs; check_ai_ui.py runs the real importer on invented logs.
    write_file(root, "Plugin/helper/ai_import.py", 'print(\'{"changed_files": 0}\', flush=True)\n')
    write_file(root, "Modals/FileBrowser/FileBrowserSurfaceModal.qml", 'import QtQuick\nItem {property string browserTitle;property string browserType;property string mode;property string defaultName;property var filters;property bool opened:false;signal accepted(var paths);signal rejected();function open(){opened=true;} function close(){opened=false;rejected();}}')
    write_file(root, "Modals/Common/ConfirmModal.qml", 'import QtQuick\nItem {property var options:null;function showWithOptions(value){options=value;}}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dms-source", type=Path, required=True, help="DMS quickshell source directory")
    parser.add_argument("--common-source", type=Path, required=True, help="Shared-widget source containing Common and DCommon")
    parser.add_argument("--only", choices=("startup", "manage"), help="run one of the two walks")
    args = parser.parse_args()
    for name in (args.only,) if args.only else ("startup", "manage"):
        walk(args, name)


def walk(args, name):
    plugin = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="wellbeing-startup-") as folder:
        root = Path(folder)
        prepare_imports(root, plugin, args.dms_source, args.common_source)
        shutil.copyfile(plugin / f"tests/fixtures/{name}_ui.qml", root / "shell.qml")
        for folder in ("state", "cache", "config", "runtime"):
            (root / folder).mkdir(mode=0o700)
        screen = root / "screen.json"
        screen.write_text(json.dumps({"screens": [{"name": "fixture", "width": 1600, "height": 1000}]}))
        # An empty home: the app imports the AI logs it finds there, and a check must not read or wait for real ones.
        (root / "home").mkdir()
        env = {**os.environ, "HOME": str(root / "home"), "QT_QPA_PLATFORM": f"offscreen:configfile={screen}", "QSG_RHI_BACKEND": "software",
               "XDG_STATE_HOME": str(root / "state"), "XDG_CACHE_HOME": str(root / "cache"),
               "XDG_CONFIG_HOME": str(root / "config"), "XDG_RUNTIME_DIR": str(root / "runtime"), "DIGITAL_ACTIVITY_NOW_HOUR": "23"}
        env.pop("WAYLAND_DISPLAY", None)
        today = dt.date.today()
        days = [{"date": str(today - dt.timedelta(days=i)), "active": 1600,
                 "apps": {f"app{j}": 10 for j in range(160)}} for i in range(3)]
        # Saved twice while it ran, yesterday had one minute of use at any time of the day this check may run.
        yesterday = {"date": days[1]["date"], "active": 60, "apps": {}}
        for request in ({"today": yesterday["date"], "now_minute": 1, "days": [yesterday]},
                        {"today": yesterday["date"], "now_minute": 1439, "days": [yesterday]}, {"today": str(today), "days": days}):
            subprocess.run(["python3", str(plugin / "helper/main.py")], env=env, input=json.dumps({"operation": "ingest", **request}),
                           text=True, capture_output=True, check=True)
        subprocess.run(["python3", str(plugin / "helper/main.py")], env=env, text=True,
                       input=json.dumps({"operation": "record_activity", "session": "test", "sequence": 1,
                                         "activity": [{"date": str(today), "apps": {
                                             "app0": {"openings": 2, "switches": 3},
                                             "app3": {"openings": 1, "switches": 0},
                                         }}]}), capture_output=True, check=True)
        keyboard_session = "a" * 32
        keyboard_device = "b" * 64
        for request in (
            {"operation": "pointing_record", "devices": [
                {"id": "d" * 64, "name": "Fixture USB mouse", "kind": "mouse"},
                {"id": "e" * 64, "name": "Fixture touchpad", "kind": "touchpad"},
            ]},
            {"operation": "keyboard_begin", "session": keyboard_session},
            {"operation": "keyboard_record", "session": keyboard_session, "sequence": 1,
             "devices": [{"id": keyboard_device, "name": "Fixture keyboard", "hours":
                          [{"date": today.isoformat(), "hour": 12, "utc_offset": 0,
                            "counts": {"30": 4, "113": 2}, "repeats": {"30": 11}}]}]},
        ):
            subprocess.run(["python3", str(plugin / "helper/main.py")], input=json.dumps(request),
                           env=env, text=True, capture_output=True, check=True)
        # Seed model-level detections without touching the live collector or archive.
        seed = """from datetime import date, timedelta
from pointing_metrics import write_batch
from screen_activity import Activity
from screen_geometry import Output
from screen_store import record as record_screens
import datetime as dt
from store import connect,archive_path
from device_registry import manage
from device_presence import observe
db=connect(archive_path())
session='a'*32
connections=[]
for digit,kind,transport,label in [('b','keyboard','unknown','Fixture keyboard with a very long name for testing the responsive activity selector at narrow and wide widths'),
 ('d','mouse','usb','Fixture USB mouse'),('e','touchpad','unknown','Fixture touchpad'),
 ('f','mouse','bluetooth','Pending Bluetooth mouse'),('9','mouse','usb','Spare receiver')]:
 source=digit*64
 connections.append(dict(id=source,name=label,transport=transport,kind=kind,
  sources=[source] if kind=='keyboard' else [],previous=[],
  pointing_sources=[] if kind=='keyboard' else [source]))
observe(db,dict(session=session,sequence=1,observed_at='2026-12-01T00:00:00+00:00',connections=connections))
for item in connections[:3]:
 manage(db,dict(operation='device_add',session=session,hardware=item['id'],name=item['name']))
observe(db,dict(session=session,sequence=2,observed_at='2026-12-01T00:01:00+00:00',
 connections=[item for item in connections if item['kind'] != 'touchpad']))
today = date.today()
hour=dict(date=today.isoformat(), hour=12, utc_offset=0, buttons={'272': 100, '273': 8}, doubles=8,
          counts=7000, distance_observed=True, contact_mm=0, scroll=[93,72,4,15],
          scroll_axes=[True,True], active_ms=360000, sessions={'1':360000})
with db:
 write_batch(db,session,[dict(id='d'*64,name='Fixture USB mouse',kind='mouse',
  hours=[hour,dict(hour,date=(today-timedelta(days=1)).isoformat(),buttons={'272':80,'273':10},
                  scroll=[100,61,6,20])]),
  dict(id='e'*64,name='Fixture touchpad',kind='touchpad',
       hours=[dict(hour,buttons={'272':12,'273':3},counts=0,contact_mm=320,scroll=[5,2,0,0])])])
# Two disposable displays, with a different prior-period click baseline.
displays = {
 'eDP-1': Output("41", "Fixture laptop", "synthetic:1", 0, 0, 1920, 1080, 1920, 1080, 340, 190, 60, 1, 0, True, False),
 'DP-1': Output("42", "Fixture portrait", "synthetic:2", 1920, 0, 1200, 1920, 1200, 1920, 260, 420, 60, 1, 0, True, False),
}
for sequence, date, click_count in [(1, today-timedelta(days=1), 1), (2, today, 2)]:
 timestamp = dt.datetime.combine(date, dt.time(12)).timestamp()
 display_activity = Activity(wall_offset_ms=int(timestamp*1000))
 display_activity.advance(1_000_000)
 display_activity.snapshot(1_000_000, True, 'eDP-1', (300, 200), displays)
 for click in range(click_count):
  display_activity.receive(1_100_000 + click * 100_000, ["C\t300\t200"])
 display_activity.advance(2_000_000)
 record_screens(db,dict(session='8'*32,sequence=sequence,observed_at=timestamp,**display_activity.bundle(True)))
db.close()
"""
        subprocess.run(["python3", "-c", seed], env={**env, "PYTHONPATH": str(plugin / "helper")},
                       text=True, check=True)
        entries = []
        for app, color in (("app0", "red"), ("app1", "blue")):
            icon = root / f"{app}.svg"
            icon.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16" fill="{color}"/></svg>')
            entries.append({"raw_id": app, "name": "Test Editor", "component_id": "org.test.Editor", "icon_path": str(icon)})
        subprocess.run(["python3", str(plugin / "helper/main.py")], env=env,
                       input=json.dumps({"operation": "catalog_update", "enrich": False, "entries": entries}),
                       text=True, capture_output=True, check=True)
        # Two copies of earlier updates, which the restore in the walk adds a third to.
        for stamp in ("8-20261201T214257379294", "9-20261202T141932949578"):
            (root / f"state/dms/plugins/wellbeingInsights/before-schema-{stamp}.sqlite3").write_bytes(b"copy")
        try:
            result = subprocess.run(["qs", "--no-color", "-p", str(root)], env=env,
                                    text=True, capture_output=True, timeout=75)
        except subprocess.TimeoutExpired as error:
            logs = ((error.stdout or b"") + (error.stderr or b"")).decode(errors="replace")
            raise RuntimeError(f"The {name} walk timed out:\n{logs}") from error
        log = result.stdout + result.stderr
        plugin_logs = "\n".join(line for line in log.splitlines() if "@Plugin/" in line or "@shell.qml" in line)
        broken = [line for line in plugin_logs.splitlines() if any(term in line for term in (
            "TypeError", "ReferenceError", "Binding loop", "Cannot anchor", "Unable to assign", "Cannot assign"))]
        if result.returncode or f"{name.upper()}_UI_PASS" not in log or broken:
            raise RuntimeError(f"The {name} walk exited {result.returncode}:\n{log}")
        print("PASS:", {
            "startup": "dashboard tiles, opening on a page or app, overview scrubbing, shortcuts, search, measures, calendar, chart drill-down, every page from 430 to 880 px, minimising, closing and reopening",
            "manage": "combining and separating apps, adding, renaming, continuing, combining, separating and deleting devices, tracking settings, export, backup, a refused file, restore with its settings and undo, safety copies, and deletion"}[name])


if __name__ == "__main__":
    main()
