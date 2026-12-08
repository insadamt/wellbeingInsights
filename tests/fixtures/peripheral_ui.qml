// Exercises the new reports with the real DMS controls and the disposable SQLite archive.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import "Plugin" as Plugin
import "Plugin/ui/v2_0_0_dev_19" as UI

ShellRoot {
    id: root
    property int stage: 0
    QtObject {
        id: service
        function setGlobalVar() {}
        function loadPluginData(plugin, key, fallback) { return key === "keyboardTracking" ? false : fallback; }
        function savePluginData() {}
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }
    Window {
        visible: true
        width: 740
        height: 620
        UI.ScreensPage { id: screens; anchors.fill: parent; controller: daemon; live: root.stage < 4; visible: live }
        UI.PointingPage { id: pointing; anchors.fill: parent; controller: daemon; live: root.stage >= 4; visible: live }
        UI.SectionNavigation { id: navigation; visible: false; area: "devices" }
    }

    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) {
            const result = find(child, name);
            if (result) return result;
        }
        return null;
    }
    function expect(boolean, message) {
        if (!boolean) throw new Error(message);
    }

    Timer {
        interval: 80
        running: true
        repeat: true
        onTriggered: {
            try {
                if (root.stage === 0 && screens.report) {
                    root.expect(navigation.sections.includes("screens"), "Device sidebar has no Screens entry");
                    root.expect(screens.report.metrics.clicks === 1 && screens.report.metrics.pixels === 50,
                                "Screen metrics and data were lost");
                    root.expect(screens.report.grid.click[20] === 1, "Localized click is absent");
                    root.expect(!!root.find(screens, "digitalActivityHeatmapMetric"), "Heatmap selector was not created");
                    screens.distributionMetric = "pixels";
                    root.stage++;
                } else if (root.stage === 1 && screens.report?.distribution[0]?.value === 50) {
                    screens.deviceId = screens.report.devices[0].id;
                    screens.heatmapScreen = screens.report.screens[0].id;
                    screens.selection = {kind: "all"};
                    screens.refresh();
                    root.stage++;
                } else if (root.stage === 2 && screens.report?.request_token === screens.token) {
                    root.expect(screens.report.screens.length === 1, "Screen selector did not scope the report");
                    root.expect(screens.report.current.start === daemon.currentDate, "All-time period did not load");
                    screens.metric = "metres";
                    root.stage++;
                } else if (root.stage === 3 && screens.report?.request_token === screens.token) {
                    root.expect(screens.report.timeline[0]?.value === 0.02, "Metric selector did not change the trend");
                    root.stage++;
                } else if (root.stage === 4 && pointing.report) {
                    root.expect(pointing.report.metrics.clicks === 3, "Pointing counts were not loaded");
                    root.expect(pointing.report.buttons["284"] === 1, "An extra physical button was lost");
                    pointing.deviceKind = "touchpad";
                    root.stage++;
                } else if (root.stage === 5 && pointing.report?.request_token === pointing.token) {
                    root.expect(pointing.report.metrics.clicks === null, "Device type filter still includes a mouse");
                    console.warn("PERIPHERAL_UI_PASS");
                    Qt.exit(0);
                }
            } catch (error) {
                console.error("PERIPHERAL_UI_FAIL", root.stage, error, error.stack);
                Qt.exit(1);
            }
        }
    }
}
