// Renders one page of observed Wi-Fi sessions and the selected scope's period statistics.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format

Column {
    id: root
    property var report: null
    property string scope: "global"
    property string scopeId: ""
    readonly property var summary: report?.summary ?? {}
    readonly property var scopes: [{key: "global", icon: "public", name: I18n.trFor("wellbeingInsights", "All networks")}]
        .concat((report?.groups ?? []).map(group => ({key: "group:" + group.id, name: group.name, icon: group.icon})))
        .concat((report?.networks ?? []).map(network => ({key: "network:" + network.id, name: network.name, icon: network.icon})))
    signal scopeRequested(string scope, string identifier)
    signal pageRequested(int page)
    spacing: Theme.spacingM

    DDropdown {
        id: scopePicker
        objectName: "digitalActivityNetworkHistoryScope"
        width: parent.width
        text: I18n.trFor("wellbeingInsights", "Network")
        optionValues: root.scopes.map(scope => scope.key)
        options: root.scopes.map(scope => scope.name)
        optionIcons: root.scopes.map(scope => scope.icon)
        enableFuzzySearch: true
        currentValue: root.scope === "global" ? "global" : root.scope + ":" + root.scopeId
        onValueChanged: value => {
            const parts = value.split(":");
            root.scopeRequested(parts[0], parts[1] ?? "");
        }
    }

    Grid {
        id: summaryTiles
        width: parent.width
        columns: width < Theme.fontSizeMedium * 28 ? 2 : 3
        spacing: Theme.spacingS
        Repeater {
            model: [
                {label: "Connections", icon: "wifi", value: root.summary.connections ?? "—"},
                {label: "Average session", icon: "schedule", value: Format.duration(root.summary.average_ms)},
                {label: "Longest session", icon: "timer", value: Format.duration(root.summary.longest_ms)},
                {label: "Received", icon: "download", value: Format.bytes(root.summary.rx)},
                {label: "Sent", icon: "upload", value: Format.bytes(root.summary.tx)}
            ]
            MetricTile {
                required property var modelData
                width: (summaryTiles.width - (summaryTiles.columns - 1) * summaryTiles.spacing) / summaryTiles.columns
                label: I18n.trFor("wellbeingInsights", modelData.label)
                iconName: modelData.icon
                value: String(modelData.value)
                showDelta: false
            }
        }
    }
    StyledText {
        visible: !(root.report?.sessions?.length)
        text: I18n.trFor("wellbeingInsights", "No sessions in this period")
        color: Theme.surfaceVariantText
    }
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: root.report?.sessions ?? []
            NetworkRow {
                required property var modelData
                width: parent.width
                label: modelData.name + " · " + modelData.interface
                subtitle: Format.timestamp(modelData.start_ms) + "\n"
                    + (modelData.ended ? Format.timestamp(modelData.last_ms) : I18n.trFor("wellbeingInsights", "Connected"))
                wrapSubtitle: true
                value: Format.pair(modelData.rx, modelData.tx)
                detail: Format.duration(modelData.duration_ms)
            }
        }
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingS
        visible: (root.summary.sessions ?? 0) > (root.report?.page_size ?? 30)
        DButton {
            text: I18n.trFor("wellbeingInsights", "Newer")
            iconName: "navigate_before"
            variant: "text"
            enabled: (root.report?.page ?? 0) > 0
            onClicked: root.pageRequested(root.report.page - 1)
        }
        DButton {
            text: I18n.trFor("wellbeingInsights", "Older")
            iconName: "navigate_next"
            variant: "text"
            enabled: ((root.report?.page ?? 0) + 1) * (root.report?.page_size ?? 30) < (root.summary.sessions ?? 0)
            onClicked: root.pageRequested(root.report.page + 1)
        }
    }
}
