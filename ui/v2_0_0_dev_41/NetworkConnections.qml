// Every known Wi-Fi network and group with its traffic in the period. A row shows its sessions; groups can be edited.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "Comparison.js" as Comparison
import "NetworkFormatDecimal.js" as Bytes
import "Traffic.js" as Traffic

Column {
    id: root
    objectName: "networkConnectionsView"
    property var report: null
    property var selection: ({kind: "day"})
    property string search: ""
    readonly property var networks: report?.networks ?? []
    readonly property var groups: report?.groups ?? []
    readonly property bool fair: Comparison.hasPercent(report?.comparison_basis, selection.kind)
    readonly property var entries: groups.concat(networks.filter(network => !network.group_id)).filter(entry => {
        const text = [entry.name].concat((entry.members ?? []).map(member => member.name)).join(" ").toLowerCase();
        return search.trim().toLowerCase().split(/\s+/).every(term => text.includes(term));
    })
    readonly property real most: Math.max(1, ...entries.map(entry => Traffic.of(entry) ?? 0))
    signal historyRequested(string type, string identifier)
    signal editRequested(var group)
    signal searchCleared()
    spacing: Theme.spacingM
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    DataTable {
        objectName: "networkConnectionTable"
        width: parent.width
        loading: root.report === null
        opens: true
        sortColumn: 3
        columns: [{label: root.tr("Network")}, {label: root.tr("Received"), width: 5.5, priority: 2}, {label: root.tr("Sent"), width: 5.5, priority: 3}, {label: root.tr("Total"), width: 5.5, priority: 0}].concat(root.fair ? [{label: root.tr("Change"), width: 4.4, priority: 1}] : [])
        rows: root.entries.map(entry => {
            const total = Traffic.of(entry), change = Traffic.change(entry, entry.delta_rx, entry.delta_tx);
            return {id: entry.id, type: entry.type, group: entry.type === "group" ? entry : null, objectName: "networkConnectionCard", icon: entry.icon, live: entry.connected, tag: entry.type === "group" ? root.tr("%1 networks").arg(entry.members.length) : "",
                muted: total === null, bar: (total ?? 0) / root.most, action: root.groups.length === 0 ? undefined : entry.type === "group" ? {icon: "edit", tip: root.tr("Edit group"), objectName: "networkGroupEdit"} : {icon: "chevron_right", tip: root.tr("Show sessions")},
                cells: [entry.name, {text: Bytes.bytes(entry.rx), value: entry.rx}, {text: Bytes.bytes(entry.tx), value: entry.tx}, {text: Bytes.bytes(total), value: total}, {delta: change, exact: Bytes.change(change)}]};
        })
        onRowClicked: row => root.historyRequested(row.type, row.id)
        onActionClicked: row => row.group ? root.editRequested(row.group) : root.historyRequested(row.type, row.id)
    }
    EmptyState {
        width: parent.width
        visible: root.report !== null && root.entries.length === 0
        iconName: root.search ? "search_off" : "wifi_off"
        text: root.search ? root.tr("No network matches “%1”").arg(root.search) : root.tr("Wi-Fi networks appear here once you have connected to them")
        actionText: root.search ? root.tr("Clear search") : ""
        onActivated: root.searchCleared()
    }
}
