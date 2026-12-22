// Exercise event batching and authoritative catch-up with a private SQLite archive.
import QtQuick
import Quickshell
import qs.Services
import "PLUGIN_DIRECTORY" as Plugin

ShellRoot {
    id: root
    property int phase: 0
    property date now: new Date(2026, 10, 27, 23, 59)
    property string lastSync: ""
    property double rolledAt: 0
    property int helperBaseline: 0
    property double createdAt: Date.now()

    QtObject {
        id: service
        function setGlobalVar(pluginId, name, value) {}
    }
    Plugin.InsightsDaemon {
        id: daemon
        minimumUpdateInterval: 650
        rolloverDelay: 500
        localClock: () => root.now
        pluginId: "wellbeingInsights"
        pluginService: null
    }

    function check(condition, message) {
        if (condition) return true;
        console.error("SYNC_FAIL", message);
        Qt.exit(1);
        return false;
    }
    function publish(total, apps) {
        WellbeingService.publish({date: daemon.localDate(), active: total, apps: apps});
    }
    Component.onCompleted: { DMSService.clock = () => root.now; daemon.pluginService = service; }

    // Keep the source clock fixed for test scenarios, while exercising the real
    // debounce, rollover delay, source generation and serialized helper.
    Timer {
        interval: 25; repeat: true; running: true
        onTriggered: {
            const total = daemon.todaySnapshot?.current.total;
            const settled = !daemon.busy && !daemon.pending.length && !daemon.screenTimeSync.importing
                && !daemon.screenTimeSync.historyDays && !daemon.screenTimeSync.bufferedToday;
            if (!root.check(!daemon.errorMessage, daemon.errorMessage)) return;

            if (root.phase === 0 && settled && total === 600 && Date.now() - root.createdAt > 450) {
                if (!root.check(DMSService.summaryCount === 1, "Expected one startup reconciliation")) return;
                root.helperBaseline = daemon.helperStarts;
                root.lastSync = daemon.lastSync;
                root.publish(630, {editor: 630});
                root.publish(690, {editor: 680, browser: 10});
                root.phase = 1;
            } else if (root.phase === 1 && total === 690) {
                if (!root.check(daemon.helperStarts === root.helperBaseline && daemon.lastSync === root.lastSync,
                    "Live Today started a helper instead of using the DMS sample")) return;
                if (!root.check(daemon.todaySnapshot.today_apps.some(app => app.id === "browser" && app.seconds === 10),
                    "Live app list did not show unarchived usage")) return;
                daemon.busy = true;
                root.phase = 11;
            } else if (root.phase === 11 && daemon.screenTimeSync.todayReady) {
                if (!root.check(total === 690 && daemon.lastSync === root.lastSync, "Busy helper unexpectedly wrote usage")) return;
                root.publish(720, {editor: 710, browser: 10});
                daemon.busy = false;
                daemon.runNext();
                root.phase = 2;
            } else if (root.phase === 2 && settled && total === 720) {
                if (!root.check(DMSService.summaryCount === 1 && daemon.helperStarts === root.helperBaseline + 1,
                    "Batched save used " + (daemon.helperStarts - root.helperBaseline) + " helpers and " + DMSService.summaryCount + " summaries")) return;
                root.lastSync = daemon.lastSync;
                root.publish(720, {browser: 10, editor: 710});
                root.phase = 3;
            } else if (root.phase === 3 && settled) {
                if (!root.check(daemon.lastSync === root.lastSync, "Duplicate payload ran Python")) return;
                WellbeingService.available = false;
                root.publish(740, {editor: 740});
                DMSService.previousActive = 180;
                DMSService.active = 800;
                DMSService.holdResponse = true;
                WellbeingService.available = true;
                root.publish(750, {editor: 750}); // An older notification overtaken by the summary.
                root.phase = 4;
            } else if (root.phase === 4 && DMSService.heldReply) {
                DMSService.heldReply();
                DMSService.holdResponse = false;
                root.phase = 5;
            } else if (root.phase === 5 && settled && total === 800) {
                if (!root.check(DMSService.summaryCount === 2, "Reconnect did not reconcile once")) return;
                daemon.requestQuery({kind:"day", anchor:"2026-11-26", request_token:"offline-day"}, "historyTest");
                root.phase = 6;
            } else if (root.phase === 6 && daemon.results.historyTest?.request_token === "offline-day") {
                if (!root.check(daemon.results.historyTest.current.total === 180, "Offline history was lost")) return;
                // DMS stopped without saving its last half minute. That is still the same day's count.
                WellbeingService.available = false;
                DMSService.active = 770;
                WellbeingService.available = true;
                root.phase = 61;
            } else if (root.phase === 61 && settled && DMSService.summaryCount === 3) {
                if (!root.check(total === 800, "A counter that came back short was counted twice: " + total)) return;
                root.publish(830, {editor: 830});
                root.phase = 62;
            } else if (root.phase === 62 && settled && total === 830) {
                root.now = new Date(2026, 10, 28, 0, 0);
                root.publish(10, {editor: 10});
                root.rolledAt = Date.now();
                root.phase = 71;
            } else if (root.phase === 71 && Date.now() - root.rolledAt >= 100) {
                if (!root.check(DMSService.summaryCount === 3, "Reconciled before prior-day counters settled")) return;
                DMSService.previousActive = 850;
                DMSService.active = 60;
                root.phase = 7;
            } else if (root.phase === 7 && settled && total === 60) {
                if (!root.check(DMSService.summaryCount === 4, "Rollover did not reconcile once")) return;
                daemon.requestQuery({kind:"day", anchor:"2026-11-27", request_token:"final-day"}, "historyTest");
                root.phase = 8;
            } else if (root.phase === 8 && daemon.results.historyTest?.request_token === "final-day") {
                if (!root.check(daemon.results.historyTest.current.total === 850, "Midnight lost the previous day's final counters")) return;
                console.warn("SYNC_PASS");
                Qt.quit();
            }
        }
    }
    Timer { interval: 22000; running: true; onTriggered: { console.error("SYNC_TIMEOUT", root.phase); Qt.exit(1); } }
}
