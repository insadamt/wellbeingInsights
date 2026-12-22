// Minimal offscreen Quickshell harness; fake DMS inputs, real daemon, process bridge, and SQLite.
import QtQuick
import Quickshell
import qs.Services
import "PLUGIN_DIRECTORY" as Plugin

ShellRoot {
    id: root
    property int stage: 0
    property var expectedBackups: []
    property var completedActions: []
    property var failedActions: []
    property string expectedFailure: ""
    QtObject {
        id: service
        property var globalVars: ({})
        function setGlobalVar(pluginId, name, value) { globalVars = {controller: value}; }
    }
    Plugin.InsightsDaemon { id: daemon; minimumUpdateInterval: 100; pluginId: "wellbeingInsights"; pluginService: service }
    Connections {
        target: daemon
        function onActionCompleted(operation, result, requestToken) { root.completedActions.push(requestToken); }
        function onActionFailed(operation, message, requestToken) {
            root.failedActions.push(requestToken);
            if (requestToken === root.expectedFailure) daemon.errorMessage = "";
        }
    }
    Component.onCompleted: { daemon.openWindow(); daemon.closeWindow(); }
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
            if (daemon.busy || daemon.pending.length || daemon.screenTimeSync.importing || daemon.screenTimeSync.bufferedToday || daemon.screenTimeSync.historyDays)
                return;
            const total = daemon.results.today?.current.total;
            if (root.stage === 0 && total === 600) {
                if (daemon.independentWindow || daemon.windowCreated)
                    throw new Error("Opening during preload could not be cancelled");
                DMSService.active = 900;
                root.stage = 1;
                WellbeingService.publish({date: daemon.currentDate, active: DMSService.active, apps: {editor: DMSService.active}});
            } else if (root.stage === 1 && total === 900) {
                root.stage = 2;
            } else if (root.stage === 2 && total === 900) {
                DMSService.active = 0;
                root.stage = 3;
                WellbeingService.publish({date: daemon.currentDate, active: DMSService.active, apps: {editor: DMSService.active}});
            } else if (root.stage === 3 && total === 900) {
                DMSService.active = 120;
                root.stage = 4;
                WellbeingService.publish({date: daemon.currentDate, active: DMSService.active, apps: {editor: DMSService.active}});
            } else if (root.stage === 4 && total === 1020) {
                root.stage = 5;
                daemon.requestAppQuery("editor", {kind: "day", anchor: daemon.currentDate, request_token: "bridge-latest"}, "selectionApp");
            } else if (root.stage === 5 && daemon.results.selectionApp) {
                const app = daemon.results.selectionApp;
                if (app.app_id !== "editor" || app.request_token !== "bridge-latest" || app.current.total !== 1020 || app.current.share !== 100 || app.current.active_days !== 1) {
                    console.error("BRIDGE_FAIL", "App identity, token, or aggregate mismatch");
                    Qt.exit(1);
                    return;
                }
                daemon.requestQuery({kind:"day",anchor:daemon.currentDate,request_token:"old"}, "selection");
                daemon.requestQuery({kind:"day",anchor:daemon.currentDate,request_token:"latest"}, "selection");
                daemon.requestQuery({kind:"day",anchor:daemon.currentDate,request_token:"window"}, "window");
                if (daemon.results.selection.request_token !== "latest" || daemon.results.window.request_token !== "window" || daemon.pending.length || daemon.busy)
                    throw new Error("Today cache was not synchronous or launched a redundant helper");
                daemon.archiveRevision++;
                daemon.requestQuery({kind:"day",anchor:daemon.currentDate,request_token:"refresh"}, "selection");
                daemon.requestQuery({kind:"day",anchor:daemon.currentDate,request_token:"window-refresh"}, "window");
                if (daemon.pending.filter(task => task.key === "today").length !== 1)
                    throw new Error("Equivalent Today queries were not coalesced");
                daemon.requestQuery({kind:"week",anchor:daemon.currentDate,request_token:"week"}, "selection");
                root.stage = 6;
            } else if (root.stage === 6 && daemon.results.selection?.request_token === "week") {
                if (daemon.results.window.request_token !== "window-refresh" || daemon.results.selection.period !== "week")
                    throw new Error("Fan-out overwrote another period or lost a waiting view");
                const saved = daemon.results.today;
                daemon.activeTask = {key:"today",revision:daemon.archiveRevision,request:{operation:"query"}};
                daemon.receive({ok:false,error:"simulated refresh failure"});
                if (daemon.todaySnapshot !== saved) throw new Error("Refresh failure discarded saved statistics");
                daemon.errorMessage = "";
                const date = daemon.currentDate;
                const tomorrow = new Date(date + "T12:00:00"); tomorrow.setDate(tomorrow.getDate()+1);
                daemon.updateLocalDate(Qt.formatDateTime(tomorrow,"yyyy-MM-dd"));
                daemon.receive({ok:true,result:saved});
                if (daemon.todaySnapshot || daemon.results.today) throw new Error("Old-date result survived midnight");
                daemon.updateLocalDate(date);
                WellbeingService.available = false;
                daemon.refreshToday();
                root.stage = 7;
            } else if (root.stage === 7 && daemon.todaySnapshot) {
                if (daemon.todaySnapshot.current.total !== 1020) throw new Error("Offline archive query failed");
                const first = daemon.runAction("backup", Qt.resolvedUrl("state/backup-one.json").toString().replace("file://", ""), false);
                const second = daemon.runAction("backup", Qt.resolvedUrl("state/backup-two.json").toString().replace("file://", ""), false);
                if (first === second) throw new Error("Distinct archive actions shared a token");
                root.expectedBackups = [first, second];
                root.stage = 9;
            } else if (root.stage === 9 && root.completedActions.length === 2) {
                if (!root.expectedBackups.every(key => root.completedActions.includes(key)))
                    throw new Error("Distinct archive actions did not complete");
                root.expectedFailure = daemon.runAction("backup", "relative.json", false);
                root.stage = 10;
            } else if (root.stage === 10 && root.failedActions.includes(root.expectedFailure)) {
                daemon.openWindow(); root.stage = 8;
            } else if (root.stage === 8 && daemon.independentWindow) {
                const window = daemon.independentWindow;
                daemon.openWindow();
                if (window !== daemon.independentWindow || window.opens !== 2 || !window.visible)
                    throw new Error("Prepared window was not reused for repeated open commands");
                daemon.closeWindow();
                console.warn("BRIDGE_PASS", total);
                Qt.quit();
            }
        }
    }
    Timer { interval: 25000; running: true; onTriggered: { console.error("BRIDGE_TIMEOUT"); Qt.exit(1); } }
}
