// The network pages with a seeded recorder: totals without the VPN, both directions, interfaces, groups, sessions and
// their filters. Depends on UiSteps.qml and the archive check_network_ui.py writes.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin

ShellRoot {
    id: root
    readonly property var view: ui.matching(daemon.independentWindow?.contentItem ?? null, item => typeof item.queryKey === "string")[0] ?? null
    readonly property var page: view?.page ?? null
    readonly property var report: page?.report ?? null
    readonly property string arabic: "شبكة العمل"
    function settled() { return !daemon.busy && daemon.pending.length === 0; }
    function open(name) { return ui.sheets(root.view).find(item => item.objectName === name && item.visible) ?? null; }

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
    Component.onCompleted: { Style.theme = Theme; Style.settings = SettingsData; daemon.openWindow("", "networkOverview"); }

    UiSteps {
        id: ui
        check: "NETWORK_UI"
        scope: root.view?.Window.window?.contentItem ?? null
        onFinished: passed => Qt.exit(passed ? 0 : 1)
        steps: [
            ["traffic counts the real link once, not the VPN on top", () => {
                if (root.report?.view !== "overview") return false;
                ui.equal([root.report.current.rx, root.report.current.tx], [100, 50], "Totals");
                ui.equal(ui.named("networkTrafficSummary").value, "150 B", "Shown total");
                ui.equal(ui.all("networkRankingRow").map(row => row.row.cells[0]).sort(), ["Fixture Home", root.arabic], "Networks");
            }],
            ["the chart switches between both directions and their sum", () => {
                const chart = ui.named("wellbeingUsageChart"), hour = chart.values.findIndex(value => value !== null && value > 0);
                ui.equal(chart.values[hour], 150, "Sum");
                ui.matching(ui.named("networkChartDirection"), item => item.modelData?.value === "tx").forEach(segment => ui.click(segment));
                ui.equal(chart.values[hour], 50, "Sent");
            }],
            ["interfaces keep virtual ones folded away until asked", () => {
                if (root.view.currentSection === "networkOverview") { root.view.select({kind: "week", anchor: daemon.currentDate}); ui.click("digitalActivityPage_networkInterfaces"); return false; }
                if (root.report?.view !== "interfaces" || root.page.selection.kind !== "week") return false;
                ui.equal(ui.all("networkInterfaceRow").map(row => row.row.cells[0]), ["wlan-fixture"], "Physical interfaces");
                const change = ui.named("digitalActivityChange", ui.named("networkInterfaceRow"));
                ui.expect(change?.delta?.seconds === -30, "The week before is compared wrongly: " + JSON.stringify(change?.delta));
                ui.click("networkVirtualToggle");
                ui.equal(ui.all("networkInterfaceRow").map(row => row.row.cells[0]), ["wlan-fixture", "vpn-fixture"], "All interfaces");
            }],
            ["one interface opens with its own chart and way back", () => {
                if (root.page.interfaceId === "") { ui.click(ui.named("networkInterfaceRow")); return false; }
                if (root.report?.interface_id !== root.page.interfaceId || !root.settled()) return false;
                ui.equal([ui.named("digitalActivityPageTitle").text, root.view.backDestination], ["wlan-fixture", "Back to Interfaces"], "Header");
                ui.equal(ui.named("networkInterfaceSummary").value, "150 B", "Total of the interface");
                ui.press(Qt.Key_Escape);
                ui.equal(root.page.interfaceId, "", "Interface after Escape");
            }],
            ["networks sort by any column and are found by part of their name", () => {
                if (root.view.currentSection !== "networkConnections") { ui.click("digitalActivityPage_networkConnections"); return false; }
                if (root.report?.view !== "connections") return false;
                const table = ui.named("networkConnectionTable");
                ui.equal(table.ordered.map(row => row.cells[0]), ["Fixture Home", root.arabic], "Largest first");
                table.sortBy(2);
                ui.equal(table.ordered[0].cells[0], root.arabic, "Most sent");
                table.sortBy(3);
                ui.named("networkConnectionSearch").text = "شبكة";
                ui.equal(table.ordered.map(row => row.cells[0]), [root.arabic], "Search result");
                ui.press(Qt.Key_Escape);
                ui.named("networkConnectionSearch").clear();
            }],
            ["a group needs a name and two networks, then adds their history up", () => {
                const form = root.open("digitalActivityNetworkGroupSheet");
                if ((root.report?.groups.length ?? 0) === 1) {
                    if (form) return false;
                    const group = root.report.groups[0];
                    ui.equal([group.name, group.rx, group.members.length], ["Both", 70, 2], "Group");
                    return true;
                }
                if (!form) { ui.once("new group", () => ui.click("digitalActivityNetworkNewGroup")); return false; }
                if (!form.opened) return false;
                ui.once("fill group", () => {
                    const save = ui.named("digitalActivityNetworkGroupSave");
                    ui.expect(!save.enabled && ui.shows("Enter a name"), "The sheet does not say what is missing");
                    ui.type(ui.named("digitalActivityNetworkGroupName"), "Both");
                    ui.expect(!save.enabled && ui.shows("Choose at least two networks"), "One reason did not follow the other");
                    ui.all("digitalActivityNetworkGroupMember").forEach(row => ui.click(row));
                    ui.click(save);
                });
                return false;
            }],
            ["following a group shows only its sessions", () => {
                if (root.view.currentSection === "networkConnections") { if (root.settled()) ui.click(ui.all("networkConnectionCard").find(row => row.row.type === "group")); return false; }
                if (root.report?.view !== "history" || root.page.scope !== "group" || !root.settled()) return false;
                ui.equal(root.report.summary.rx, 70, "Received by the group");
                ui.equal(ui.named("networkHistorySummary").value, String(root.report.summary.sessions), "Sessions");
                ui.choose("digitalActivityNetworkHistoryScope", "network:" + root.report.networks.find(network => network.name === "Fixture Home").id);
            }],
            ["and one network shows only its own", () => {
                if (root.page.scope !== "network" || !root.settled() || root.report?.summary.rx !== 40) return false;
                ui.expect(ui.all("networkHistorySession").every(row => row.row.cells[0] === "Fixture Home"), "Another network's session is listed");
            }],
            ["the group is undone from its own sheet", () => {
                const form = root.open("digitalActivityNetworkGroupSheet");
                if (root.view.currentSection !== "networkConnections") { ui.click("digitalActivityPage_networkConnections"); return false; }
                if (root.report?.view !== "connections" || !root.settled()) return false;
                if (root.report.groups.length === 0) return !form;
                if (!form) { ui.once("edit group", () => ui.click("networkGroupEdit")); return false; }
                if (!form.opened) return false;
                ui.once("ungroup", () => ui.click("digitalActivityNetworkUngroup"));
                return false;
            }]
        ]
    }
}
