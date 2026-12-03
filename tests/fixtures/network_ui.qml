// Checks the Network entry point and all destinations with real DMS widgets and seeded local data.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin

ShellRoot {
    id: root
    property int stage: 0
    property var view: null
    property var network: null
    QtObject {
        id: service
        property var controller: null
        signal pluginDataChanged(string pluginId)
        function loadPluginData(id, key, fallback) { return key === "keyboardTracking" ? false : fallback; }
        function savePluginData() {}
        function setGlobalVar(id, name, value) { controller = value; }
        function getGlobalVar(id, name, fallback) { return controller ?? fallback; }
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }

    Component.onCompleted: {
        Style.theme = Theme;
        Style.settings = SettingsData;
        daemon.openWindow();
    }
    function matching(item, predicate) {
        if (!item) return [];
        let found = predicate(item) ? [item] : [];
        for (const child of item.children ?? []) found = found.concat(matching(child, predicate));
        return found;
    }
    function named(item, name) { return matching(item, child => child.objectName === name)[0] ?? null; }
    function expect(value, message) { if (!value) throw new Error(message); }

    Timer {
        running: true
        interval: 16000
        onTriggered: { console.error("NETWORK_UI_FAIL timeout", root.stage, root.network?.reportToken); Qt.exit(1); }
    }
    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            try {
                if (root.stage === 0 && daemon.independentWindow?.visible) {
                    root.view = root.matching(daemon.independentWindow.contentItem, item => typeof item.queryKey === "string")[0];
                    const tab = root.named(root.view, "digitalActivityNetworkTab");
                    root.expect(tab !== null && tab.visible, "Network tab did not render");
                    tab.clicked();
                    root.network = root.named(root.view, "digitalActivityNetworkPage");
                    root.expect(root.view.currentSection === "networkOverview" && root.network, "Network Overview did not open");
                    root.stage++;
                } else if (root.stage === 1 && root.network.report?.view === "overview") {
                    const report = root.network.report;
                    root.expect(report.current.rx === 100 && report.current.tx === 50, "Global totals did not exclude the VPN");
                    root.expect(report.rankings.length === 2, "Rankings missing");
                    root.expect(root.named(root.network, "wellbeingUsageChart").recordedPoints === 1, "Chart has no collected point");
                    root.network.select({kind: "week", anchor: daemon.currentDate});
                    root.stage++;
                } else if (root.stage === 2 && root.network.report?.chart.length === 7) {
                    root.view.navigate("networkInterfaces");
                    root.stage++;
                } else if (root.stage === 3 && root.network.report?.view === "interfaces") {
                    root.expect(root.network.report.interfaces.find(link => link.name === "vpn-fixture").rx === 200, "Virtual interface history missing");
                    daemon.independentWindow.contentItem.Window.window.width = 560;
                    root.view.navigate("networkConnections");
                    root.stage++;
                } else if (root.stage === 4 && root.network.report?.view === "connections") {
                    root.named(root.network, "digitalActivityNetworkNewGroup").clicked();
                    root.stage++;
                } else if (root.stage === 5 && root.named(root.network, "digitalActivityNetworkGroupName")) {
                    root.named(root.network, "digitalActivityNetworkGroupName").text = "Fixture group";
                    const members = root.matching(root.network, item => item.objectName === "digitalActivityNetworkGroupMember");
                    root.expect(members.length === 2, "No group member rows");
                    for (const member of members) member.clicked();
                    const save = root.named(root.network, "digitalActivityNetworkGroupSave");
                    root.expect(save.enabled, "Valid group cannot be saved");
                    save.clicked();
                    root.stage++;
                } else if (root.stage === 6 && root.network.report?.groups?.length === 1) {
                    const group = root.network.report.groups[0];
                    root.expect(group.name === "Fixture group" && group.rx === 70 && group.members.length === 2, "Group lost historical member traffic");
                    root.network.openHistory("group", group.id);
                    root.stage++;
                } else if (root.stage === 7 && root.network.report?.view === "history") {
                    root.expect(root.network.report.summary.connections === 2 && root.network.report.summary.rx === 70, "Group history is incorrect");
                    const picker = root.named(root.network, "digitalActivityNetworkHistoryScope");
                    picker.valueChanged("network:" + root.network.report.networks[0].id);
                    root.stage++;
                } else if (root.stage === 8 && root.network.report?.request_token === root.network.reportToken) {
                    root.expect(root.network.report.summary.connections === 1 && root.network.report.sessions.length === 1, "Member history did not stay independent");
                    root.view.switchArea("wellbeing");
                    root.expect(root.view.currentSection === "insights", "Existing Wellbeing route was lost");
                    root.view.switchArea("devices");
                    root.expect(root.view.currentSection === "keyboard", "Existing Devices route was lost");
                    root.view.switchArea("network");
                    root.expect(root.view.currentSection === "networkHistory", "Network destination was not preserved");
                    console.warn("NETWORK_UI_PASS");
                    Qt.exit(0);
                }
            } catch (error) {
                console.error("NETWORK_UI_FAIL", root.stage, error, error.stack);
                Qt.exit(1);
            }
        }
    }
}
