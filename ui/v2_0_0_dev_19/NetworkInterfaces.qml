// Every physical interface with its link and traffic, and the busiest virtual ones behind a switch. One interface
// opens with its own history.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison
import "NetworkFormatDecimal.js" as Bytes
import "NetworkInterfaceLabels.js" as Labels
import "Traffic.js" as Traffic

Column {
    id: root
    objectName: "networkInterfacesView"
    property var report: null
    property string openId: ""
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    property var scrollHost: null
    property bool showsVirtual: false
    readonly property var all: report?.interfaces ?? []
    readonly property var physical: all.filter(link => link.physical)
    readonly property var virtual: all.filter(link => !link.physical)
    readonly property var opened: openId === "" ? null : all.find(link => link.id === openId) ?? null
    readonly property bool fair: Comparison.hasPercent(report?.comparison_basis, selection.kind)
    signal interfaceRequested(string identifier)
    signal periodRequested(var selection)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function rate(link) { return link.rate ? Bytes.bytes((link.rate[0] ?? 0) + (link.rate[1] ?? 0), true) : "—"; }
    function rowsOf(links) {
        return links.map(link => {
            const change = Traffic.change(link, link.delta_rx, link.delta_tx);
            return {id: link.id, objectName: "networkInterfaceRow", icon: link.kind === "wifi" ? "wifi" : link.kind === "ethernet" ? "settings_ethernet" : "lan", live: link.status === "up", muted: link.status === "absent" && !Traffic.of(link),
                cells: [link.name, tr(Labels.kind(link.kind)), {text: rate(link), value: link.rate ? (link.rate[0] ?? 0) + (link.rate[1] ?? 0) : null}, {text: Bytes.bytes(link.rx), value: link.rx}, {text: Bytes.bytes(link.tx), value: link.tx}, fair ? {delta: change, exact: Bytes.change(change)} : ""]};
        });
    }
    readonly property var columns: [{label: tr("Interface")}, {label: tr("Type"), width: 7, priority: 3, align: "left"}, {label: tr("Now"), width: 6, priority: 2}, {label: tr("Received"), width: 5.5, priority: 0}, {label: tr("Sent"), width: 5.5, priority: 0}].concat(fair ? [{label: tr("Change"), width: 4.4, priority: 1}] : [])

    // ===== List =====
    Column {
        width: parent.width
        visible: root.openId === ""
        spacing: Theme.spacingXL
        DataTable { objectName: "networkPhysicalInterfaces"; width: parent.width; loading: root.report === null; placeholders: 2; opens: true; columns: root.columns; rows: root.rowsOf(root.physical); onRowClicked: row => root.interfaceRequested(row.id) }
        EmptyState { width: parent.width; visible: root.report !== null && root.physical.length === 0; iconName: "lan"; text: root.tr("No network interface has been seen yet") }
        Column {
            width: parent.width
            visible: root.virtual.length > 0
            spacing: Theme.spacingXS
            SectionTitle {
                width: parent.width
                title: root.tr("Virtual interfaces")
                count: String(root.virtual.length + (root.report?.omitted ?? 0))
                note: root.tr("Containers, bridges and tunnels. Their traffic also passes a physical interface, so totals leave it out.")
                DButton {
                    objectName: "networkVirtualToggle"
                    variant: "text"
                    textColor: Theme.surfaceText
                    buttonHeight: Theme.buttonHeightXXS
                    iconName: root.showsVirtual ? "expand_less" : "expand_more"
                    iconSize: Theme.iconSizeSmall
                    text: root.showsVirtual ? root.tr("Hide") : root.tr("Show")
                    onClicked: root.showsVirtual = !root.showsVirtual
                }
            }
            DataTable { objectName: "networkVirtualInterfaces"; width: parent.width; visible: root.showsVirtual; opens: true; columns: root.columns; rows: root.showsVirtual ? root.rowsOf(root.virtual) : []; onRowClicked: row => root.interfaceRequested(row.id) }
            Caption { visible: root.showsVirtual && (root.report?.omitted ?? 0) > 0; text: root.tr("%1 more with little or no traffic are left out").arg(root.report?.omitted ?? 0) }
        }
    }
    // ===== One interface =====
    Column {
        width: parent.width
        visible: root.openId !== ""
        spacing: Theme.spacingXL
        Headline {
            objectName: "networkInterfaceSummary"
            width: parent.width
            readonly property var change: root.opened ? Traffic.change(root.opened, root.opened.delta_rx, root.opened.delta_tx) : null
            label: Comparison.heading(text => root.tr(text), root.tr("Data"), root.selection, root.today, root.firstDay, Qt.locale())
            value: Bytes.bytes(Traffic.of(root.opened))
            number: Traffic.of(root.opened) ?? 0
            loading: root.opened === null
            period: root.selection.kind
            basis: root.report?.comparison_basis ?? null
            delta: change
            exact: Bytes.change(change)
            comparison: change ? Comparison.phrase(text => root.tr(text), basis, root.selection.kind, Bytes.bytes(Traffic.of(root.opened) - change.seconds)) : ""
            stats: root.opened ? [
                {label: root.tr("Received"), value: Bytes.bytes(root.opened.rx), delta: root.opened.delta_rx, exact: Bytes.change(root.opened.delta_rx)},
                {label: root.tr("Sent"), value: Bytes.bytes(root.opened.tx), delta: root.opened.delta_tx, exact: Bytes.change(root.opened.delta_tx)},
                {label: root.tr("Now"), value: root.rate(root.opened)},
                {label: root.tr("Link"), value: root.tr(({up: "Up", down: "Down", absent: "Gone"})[root.opened.status] ?? "Not checked"), detail: root.tr(Labels.kind(root.opened.kind))}
            ] : []
        }
        TrafficHistory {
            width: parent.width
            visible: root.report?.interface_id === root.openId
            report: visible ? root.report : null
            selection: root.selection
            today: root.today
            firstDay: root.firstDay
            scrollHost: root.scrollHost
            onOpened: next => root.periodRequested(next)
        }
        PatternSections {
            width: parent.width
            report: root.report?.interface_id === root.openId ? root.report : null
            year: Number((root.report?.current?.start ?? root.today).slice(0, 4))
            today: root.today
            firstDay: root.firstDay
            formatValue: value => Bytes.bytes(value)
            onOpened: next => root.periodRequested(next)
        }
    }
}
