// Minimal offscreen Quickshell harness; fake DMS inputs, real daemon, process bridge, and SQLite.
import QtQuick
import Quickshell
import qs.Services
import "PLUGIN_DIRECTORY" as Plugin

ShellRoot {
    id: root
    property int stage: 0
    QtObject {
        id: service
        property var globalVars: ({})
        function setGlobalVar(pluginId, name, value) { globalVars = {controller: value}; }
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }
    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            if (daemon.errorMessage) {
                console.error("BRIDGE_FAIL", daemon.errorMessage);
                Qt.exit(1);
                return;
            }
            if (daemon.busy || daemon.pending.length || daemon.importing)
                return;
            const total = daemon.results.today?.current.total;
            if (root.stage === 0 && total === 600) {
                DMSService.active = 900;
                root.stage = 1;
                daemon.synchronize();
            } else if (root.stage === 1 && total === 900) {
                root.stage = 2;
                daemon.synchronize();
            } else if (root.stage === 2 && total === 900) {
                DMSService.active = 0;
                root.stage = 3;
                daemon.synchronize();
            } else if (root.stage === 3 && total === 900) {
                DMSService.active = 120;
                root.stage = 4;
                daemon.synchronize();
            } else if (root.stage === 4 && total === 1020) {
                console.warn("BRIDGE_PASS", total);
                Qt.quit();
            }
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.error("BRIDGE_TIMEOUT"); Qt.exit(1); } }
}
