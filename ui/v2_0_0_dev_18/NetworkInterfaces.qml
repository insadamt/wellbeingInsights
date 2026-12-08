pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format
import "NetworkInterfaceLabels.js" as Labels

Column {
    id: root
    objectName: "networkInterfacesView"
    required property var report
    required property string status
    required property string selectedId
    required property string period
    required property bool live
    required property var scrollHost
    property string query: ""
    property bool virtualExpanded: false
    property int direction: 0
    signal interfaceRequested(string identifier)
    readonly property var links: report?.interfaces ?? []
    readonly property var visibleLinks: links.filter(link => (status === "all" || link.status === status)
        && [link.name, link.kind, tr(Labels.kind(link.kind))].some(term => term.toLowerCase().includes(query.trim().toLowerCase())))
    readonly property var physical: visibleLinks.filter(link => link.physical)
    readonly property var virtual: visibleLinks.filter(link => !link.physical).sort((a, b) =>
        ({up: 0, down: 1, unknown: 2, absent: 3})[a.status] - ({up: 0, down: 1, unknown: 2, absent: 3})[b.status])
    readonly property bool showVirtual: virtualExpanded || query.trim() !== "" || status !== "all"
    readonly property var selected: links.find(link => link.id === selectedId) ?? null
    readonly property var series: report?.interface_id === selectedId ? (report.chart ?? []) : []
    readonly property color muted: Theme.surfaceVariantText
    spacing: Theme.spacingM
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    Column {
        id: list
        width: parent.width
        visible: root.selectedId === ""
        spacing: Theme.spacingM
        AppSearchField {
            objectName: "networkInterfaceSearch"
            width: parent.width
            height: implicitHeight
            outlined: true
            placeholderText: root.tr("Search interfaces")
            onTextChanged: root.query = text
        }
        RowLayout {
            width: parent.width
            visible: root.physical.length > 0
            DIcon { name: "device_hub"; size: Theme.iconSizeSmall; color: Theme.surfaceText }
            StyledText { Layout.fillWidth: true; text: root.tr("Physical interfaces"); font.weight: Theme.fontWeightMedium }
            StyledText { text: String(root.physical.length); color: root.muted }
        }
        Repeater {
            model: root.physical
            NetworkInterfaceCard {
                required property var modelData
                width: list.width
                link: modelData
                period: root.period
                clickable: true
                onClicked: root.interfaceRequested(link.id)
            }
        }
        DCard {
            id: disclosure
            objectName: "networkVirtualDisclosure"
            visible: root.virtual.length > 0
            width: parent.width
            color: Theme.surfaceContainerHigh
            border.color: Theme.withAlpha(Theme.outline, 0.25)
            clickable: root.query.trim() === "" && root.status === "all"
            implicitHeight: disclosureBody.implicitHeight + pad * 2
            Accessible.name: root.tr("Virtual interfaces") + ", " + virtualCount.text
            Accessible.description: root.showVirtual ? root.tr("Expanded") : root.tr("Collapsed")
            Accessible.role: clickable ? Accessible.Button : Accessible.Pane
            onClicked: root.virtualExpanded = !root.virtualExpanded
            RowLayout {
                id: disclosureBody
                width: parent.width
                spacing: Theme.spacingM
                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: Math.min(Theme.cornerRadius, 10)
                    color: Theme.withAlpha(Theme.surfaceText, 0.10)
                    DIcon { anchors.centerIn: parent; name: "device_hub"; size: Theme.iconSizeMedium; color: Theme.surfaceText }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Theme.spacingXS
                    StyledText { Layout.fillWidth: true; text: root.tr("Virtual interfaces"); elide: Text.ElideRight }
                    StyledText {
                        id: virtualCount
                        Layout.fillWidth: true
                        text: root.tr("%1 interfaces · %2 link up").arg(root.virtual.length).arg(root.virtual.filter(link => link.status === "up").length)
                        font.pixelSize: Theme.fontSizeSmall
                        color: root.muted
                        elide: Text.ElideRight
                    }
                }
                DIcon { visible: disclosure.clickable; name: root.showVirtual ? "expand_less" : "expand_more"; size: Theme.iconSizeSmall; color: Theme.surfaceText }
            }
        }
        Column {
            id: virtualList
            width: parent.width
            visible: root.showVirtual && root.virtual.length > 0
            spacing: Theme.spacingS
            Repeater {
                model: virtualList.visible ? root.virtual : []
                NetworkRow {
                    objectName: "networkVirtualRow"
                    required property var modelData
                    width: virtualList.width
                    label: modelData.name
                    iconName: "device_hub"
                    subtitle: root.tr(Labels.status(modelData.status)) + " · " + root.tr(Labels.kind(modelData.kind))
                    value: Format.pair(modelData.rx, modelData.tx)
                    traffic: modelData
                    period: root.period
                    detail: modelData.rate ? Format.pair(modelData.rate[0], modelData.rate[1], true) : ""
                    actionable: true
                    onClicked: root.interfaceRequested(modelData.id)
                }
            }
        }
        StyledText {
            width: parent.width
            visible: root.visibleLinks.length === 0
            text: root.links.length ? root.tr("No interfaces match your search or filter") : root.report ? root.tr("No interfaces observed") : root.tr("Loading interfaces…")
            color: root.muted
            wrapMode: Text.WordWrap
        }
        RowLayout {
            width: parent.width
            visible: root.links.length > 0
            DIcon { name: "info"; size: Theme.iconSizeSmall; color: root.muted }
            StyledText { Layout.fillWidth: true; text: root.tr("Global totals include physical interfaces only."); color: root.muted; wrapMode: Text.WordWrap }
        }
    }

    Loader {
        width: parent.width
        active: root.selectedId !== "" && root.selected !== null
        visible: active
        sourceComponent: Column {
            id: detail
            width: parent.width
            spacing: Theme.spacingM
            NetworkInterfaceCard { width: detail.width; link: root.selected ?? ({}); period: root.period; clickable: false }
            UsageChart {
                id: trend
                objectName: "networkInterfaceTrend"
                width: detail.width
                title: ""
                inlineTitle: root.tr("Traffic over time")
                footerLabel: root.period === "day" ? root.tr("Hourly") : ""
                minimumPlotHeight: 125
                strokeColor: Theme.surfaceText
                color: "transparent"
                metric: "network"
                period: root.period
                live: root.live
                scrollHost: root.scrollHost
                drillDown: false
                measurementFormatter: value => Format.bytes(value)
                buckets: root.series.map(bucket => {
                    const value = root.direction ? bucket.tx : bucket.rx;
                    return Object.assign({}, bucket, {seconds: value ?? 0, observed_days: value == null ? 0 : 1});
                })
                headerControl: DButtonGroup {
                    width: Math.min(Math.max(naturalWidth + 22, 162), 220, trend.width * 0.55)
                    maximumWidth: width
                    model: [root.tr("Received"), root.tr("Sent")]
                    size: "small"
                    checkEnabled: false
                    currentIndex: root.direction
                    onSelectionChanged: (index, selected) => { if (selected) root.direction = index; }
                }
            }
        }
    }
}
