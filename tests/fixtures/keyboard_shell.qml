// Drives the real DMS daemon and Python archive against a test-only collector transport.
import QtQuick
import Quickshell
import qs.Services
import "PLUGIN_DIRECTORY" as Plugin

ShellRoot {
    id: fixture
    property int stage: 0
    property int writes: 0
    property string finished: ""
    property string action: ""

    QtObject {
        id: service
        function setGlobalVar(pluginId, key, value) {}
        function loadPluginData(pluginId, key, fallback) { return fallback; }
        function savePluginData(pluginId, key, value) {}
    }
    Plugin.InsightsDaemon {
        id: daemon
        pluginId: "wellbeingInsights"
        pluginService: service
        onKeyboardChanged: fixture.writes++
        onActionCompleted: (operation, result, key) => fixture.finished = key
        onActionFailed: (operation, message, key) => { console.error("KEYBOARD_FAIL", operation, message); Qt.exit(1); }
    }
    function query(token) {
        daemon.requestOperation({operation:"keyboard_query", request_token: token}, "fixtureKeyboard");
    }
    Timer {
        interval: 40
        repeat: true
        running: true
        onTriggered: {
            const report = daemon.results.fixtureKeyboard;
            if (fixture.stage === 0 && fixture.writes === 1 && daemon.pointingConnected?.length === 2) {
                daemon.setKeyboardInterval(1);
                fixture.query("first");
                fixture.stage = 1;
            } else if (fixture.stage === 1 && report?.request_token === "first"
                    && daemon.pointingConnected?.length === 1 && !daemon.busy) {
                if (report.current.total !== 5 || daemon.keyboardState !== "tracking") { Qt.exit(1); return; }
                daemon.requestOperation({operation:"device_catalog", request_token:"inventory"}, "fixturePointing");
                fixture.stage = 10;
            } else if (fixture.stage === 10 && daemon.results.fixturePointing?.request_token === "inventory") {
                const detections = daemon.results.fixturePointing.detections;
                if (detections.length !== 1 || detections[0].kind !== "touchpad"
                        || !daemon.pointingConnected.includes("e".repeat(64))) { Qt.exit(1); return; }
                SessionService.locked = true;
                fixture.stage = 2;
            } else if (fixture.stage === 2 && daemon.keyboardState === "suspended") {
                if (daemon.keyboardConnected.length !== 0 || daemon.pointingConnected !== null || fixture.writes !== 1) { Qt.exit(1); return; }
                SessionService.locked = false;
                fixture.stage = 3;
            } else if (fixture.stage === 3 && daemon.keyboardState === "tracking" && daemon.pointingConnected?.length === 2) {
                fixture.action = daemon.runAction("backup", Qt.resolvedUrl("state/keyboard.json").toString().replace("file://", ""), false);
                fixture.stage = 4;
            } else if (fixture.stage === 4 && fixture.finished === fixture.action) {
                fixture.query("backup");
                fixture.stage = 5;
            } else if (fixture.stage === 5 && report?.request_token === "backup") {
                if (report.current.total !== 8) { Qt.exit(1); return; }
                fixture.action = daemon.runAction("clear", "", true);
                fixture.stage = 6;
            } else if (fixture.stage === 6 && fixture.finished === fixture.action) {
                fixture.query("clear");
                fixture.stage = 7;
            } else if (fixture.stage === 7 && report?.request_token === "clear") {
                if (report.current.total !== null || report.devices.length !== 0) { Qt.exit(1); return; }
                daemon.setKeyboardTracking(false);
                if (daemon.keyboardState !== "disabled" || daemon.pointingConnected !== null) { Qt.exit(1); return; }
                console.warn("KEYBOARD_PASS");
                Qt.quit();
            }
        }
    }
    Timer { interval: 12000; running: true; onTriggered: { console.error("KEYBOARD_TIMEOUT", fixture.stage, daemon.keyboardState); Qt.exit(1); } }
}
