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
    function expectInViewport(item, description) {
        root.expect(item && item.visible && item.width > 0 && item.height > 0, description + " did not render");
        const position = item.mapToItem(root.network, 0, 0);
        root.expect(position.y >= 0 && position.y + item.height <= root.network.height, description + " is outside the viewport");
    }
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
                    const chart = root.named(root.network, "wellbeingUsageChart");
                    const dashboard = root.named(root.network, "networkOverviewDashboard");
                    root.expect(chart.recordedPoints === 1 && chart.footerValue.includes("100 B"), "Chart does not use the received peak");
                    const selector = root.named(chart, "networkChartDirection");
                    root.expect(selector.width >= 92 && selector.mapToItem(chart, 0, 0).y < 60, "Trend controls are not inside the chart header");
                    root.expect(root.named(dashboard, "networkTrafficDistribution").width > 0 && Math.abs(dashboard.receivedShare - 2/3) < 0.001, "Incorrect traffic split");
                    selector.selectionChanged(1, true);
                    root.expect(chart.footerValue.includes("50 B"), "Chart did not switch to sent traffic");
                    const picker = root.named(dashboard, "networkRankingMetric");
                    root.expect(dashboard.ranked[0].name === "Fixture Home", "Received rankings are incorrect");
                    picker.valueChanged("tx");
                    root.expect(dashboard.ranked[0].name === "شبكة العمل" && dashboard.rankedTotal === 40, "Sent rankings or their distribution are incorrect");
                    daemon.independentWindow.contentItem.Window.window.width = 560;
                    root.network.select({kind: "week", anchor: daemon.currentDate});
                    root.stage++;
                } else if (root.stage === 2 && root.network.report?.chart.length === 7) {
                    const board = root.named(root.network, "networkOverviewDashboard");
                    const chart = root.named(board, "wellbeingUsageChart");
                    const selector = root.named(chart, "networkChartDirection");
                    root.expect(root.named(board, "networkTransferSpeed").width <= board.width && selector.width >= 90, "Narrow layout lost chart controls");
                    const ranked = root.named(board, "networkRankingRow");
                    root.expect(ranked && ranked.clickable && ranked.width === board.width && ranked.height > 35, "Ranking cards do not fit a narrow window");
                    daemon.independentWindow.contentItem.Window.window.width = 1000;
                    root.view.navigate("networkInterfaces");
                    root.stage++;
                } else if (root.stage === 3 && root.network.report?.view === "interfaces") {
                    root.expect(root.network.report.interfaces.find(link => link.name === "vpn-fixture").rx === 200, "Virtual interface history missing");
                    const interfaceLabel = root.matching(root.network, item => item.text === "wlan-fixture")[0];
                    root.expectInViewport(interfaceLabel, "First interface");
                    const card = root.named(root.network, "networkInterfaceCard");
                    root.expect(card?.link?.rx === 100 && card.clickable, "Physical interface traffic or navigation missing");
                    const deltas = root.matching(card, item => item.objectName === "digitalActivityDeltaBadge" && item.visible);
                    root.expect(deltas.length === 2 && deltas[0].delta.percent === 25 && deltas[1].delta.percent === -50
                        && deltas[0].tooltipText.includes("+20 B"), "Interface deltas did not match the prior week");
                    const ui = root.named(root.network, "networkInterfacesView");
                    const disclosure = root.named(ui, "networkVirtualDisclosure");
                    root.expect(disclosure.visible && root.named(ui, "networkVirtualRow") === null, "Virtual interfaces were not collapsed");
                    disclosure.clicked();
                    const virtual = root.named(ui, "networkVirtualRow");
                    root.expect(virtual?.label === "vpn-fixture", "Virtual interface did not expand");
                    const virtualDeltas = root.matching(virtual, item => item.objectName === "digitalActivityDeltaBadge" && item.visible);
                    root.expect(virtualDeltas.length === 2 && virtualDeltas.every(badge => badge.labelText === "No baseline"), "No baseline badges missing for the virtual link");
                    const virtualLines = root.matching(virtual, item => item.objectName === "networkRowTrafficLine" && item.visible);
                    virtualLines.forEach(line => line.forceLayout());
                    root.expect(virtualLines.length === 2 && virtualLines.every(line => {
                        const amount = line.children[0];
                        const badge = root.named(line, "digitalActivityDeltaBadge");
                        return badge.visible && badge.x >= amount.x + amount.width && Math.abs(badge.y + badge.height / 2 - amount.y - amount.height / 2) < 1
                            && badge.x + badge.width <= line.width + 1;
                    }), "Virtual link badges are not beside their traffic numbers");
                    disclosure.clicked();
                    const search = root.named(ui, "networkInterfaceSearch");
                    search.forceActiveFocus();
                    search.insertText("vp");
                    search.insertText("n");
                    root.expect(search.inputFocused && search.text === "vpn" && ui.physical.length === 0 && ui.virtual.length === 1, "Search lost input focus or missed the virtual interface");
                    search.clear();
                    const filter = root.named(root.network, "networkInterfaceStatus");
                    filter.valueChanged("down");
                    root.expect(ui.visibleLinks.length === 0, "Link-status filter did not hide active links");
                    filter.valueChanged("up");
                    root.expect(ui.visibleLinks.length === 2, "Link up should show both observed interfaces");
                    filter.valueChanged("all");
                    daemon.independentWindow.contentItem.Window.window.width = 560;
                    root.named(ui, "networkInterfaceCard").clicked();
                    root.stage = 30;
                } else if (root.stage === 30 && root.network.report?.interface_id === root.network.interfaceId) {
                    const graph = root.named(root.network, "networkInterfaceTrend");
                    const card = root.matching(root.network, item => item.objectName === "networkInterfaceCard" && item.visible)[0];
                    root.expect(graph?.recordedPoints === 1 && graph.width <= root.network.width && card?.link?.rx === 100, "Interface detail did not show the scoped chart and totals");
                    root.expect(root.view.backDestination === "Back to Interfaces", "Title-bar Back destination missing");
                    root.view.goBack();
                    root.expect(root.network.interfaceId === "", "Back to Interfaces failed");
                    root.view.navigate("networkConnections");
                    root.stage = 4;
                } else if (root.stage === 4 && root.network.report?.view === "connections"
                    && root.matching(root.network, node => node.objectName === "networkConnectionName" && node.width > 0).length >= 2) {
                    const addGroup = root.named(root.network, "digitalActivityNetworkNewGroup");
                    root.expectInViewport(addGroup, "Connections controls");
                    const ui = root.named(root.network, "networkConnectionsView");
                    const current = root.named(ui, "networkCurrentConnection");
                    root.expectInViewport(current, "Current connection summary");
                    root.expect(current.modelData.connected && current.modelData.rx === 30, "Current connection used the wrong totals");
                    const currentDeltas = root.matching(current, item => item.objectName === "digitalActivityDeltaBadge" && item.visible);
                    root.expect(currentDeltas.length === 2 && currentDeltas[0].delta.percent === -50
                        && currentDeltas[1].delta.percent === 150, "Current connection deltas were incorrect");
                    const cards = root.matching(ui, child => child.objectName === "networkConnectionCard");
                    const arabic = cards.find(card => card.entry.name === "شبكة العمل");
                    const name = root.named(arabic, "networkConnectionName");
                    root.expect(name.visible && name.width > 0 && name.text === "شبكة العمل", "Arabic connection name missing");
                    const trafficLines = root.matching(arabic, item => item.objectName === "networkConnectionTrafficLine");
                    root.expect(trafficLines.length === 2, "Received and Sent should each occupy one line");
                    for (const line of trafficLines) {
                        const amount = root.named(line, "networkConnectionTrafficValue");
                        const badge = root.named(line, "digitalActivityDeltaBadge");
                        root.expect(badge.visible && badge.x >= amount.x + amount.width
                            && Math.abs(badge.y + badge.height / 2 - amount.y - amount.height / 2) < 1
                            && badge.x + badge.width <= line.width + 1, "Badge is not beside the matching traffic number");
                    }
                    const rowDeltas = root.matching(arabic, item => item.objectName === "digitalActivityDeltaBadge" && item.visible);
                    root.expect(rowDeltas.length === 2 && rowDeltas[0].delta.percent === -50, "Connection row did not show its own comparison");
                    root.expect(ui.entries[0].name === "Fixture Home" && ui.total === 70, "Received sorting or share is wrong");
                    const sort = root.named(ui, "networkConnectionSort");
                    sort.valueChanged("tx");
                    root.expect(ui.entries[0].name === "شبكة العمل" && ui.total === 40, "Sent sorting or share is wrong");
                    const search = root.named(ui, "networkConnectionSearch");
                    search.forceActiveFocus();
                    search.insertText("Fixture ");
                    search.insertText("Home");
                    root.expect(search.inputFocused && ui.entries.length === 1 && ui.entries[0].name === "Fixture Home"
                        && ui.total === 40, "Search lost focus, or changed the denominator");
                    search.clear();
                    addGroup.clicked();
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
                    root.expect(group.delta_rx.percent === -12.5 && group.delta_tx.seconds === -20, "Group deltas were not calculated from summed bytes");
                    const ui = root.named(root.network, "networkConnectionsView");
                    root.expect(ui.currentGroup?.id === group.id && ui.entries.length === 2
                        && root.view.backDestination === "Back to Connections", "Grouped summary or member list failed");
                    const search = root.named(ui, "networkConnectionSearch");
                    search.insertText("شبكة");
                    root.expect(ui.entries.length === 1 && ui.total === 40, "Searching group members changed usage totals");
                    search.clear();
                    root.network.openHistory("group", group.id);
                    root.stage++;
                } else if (root.stage === 7 && root.network.report?.view === "history") {
                    root.expect(root.network.report.summary.connections === 2 && root.network.report.summary.rx === 70, "Group history is incorrect");
                    const history = root.network.report;
                    const count = root.matching(root.network, item => item.label === "Sessions" && item.value === String(history.summary.sessions))[0];
                    root.expectInViewport(count, "Recorded session metric");
                    root.expect(root.named(root.network, "networkHistorySummary").width <= root.network.width, "History summary overflows");
                    const session = root.named(root.network, "networkHistorySession");
                    root.expect(session.entry.name.length > 0 && session.width > 0, "History card lost its session data");
                    root.named(session, "networkHistorySessionAction").clicked();
                    const details = root.named(session, "networkHistorySessionDetails");
                    root.expect(details.visible && details.text.includes(session.entry.interface), "Exact session details did not open");
                    root.named(root.network, "networkHistorySort").valueChanged("oldest");
                    root.expect(root.network.historySort === "oldest" && root.network.page === 0, "History sort did not reset page");
                    const picker = root.named(root.network, "digitalActivityNetworkHistoryScope");
                    root.expectInViewport(picker, "History scope selector");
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
