// Glance-first page summary: lead number with its plain-words comparison and seven-period trend, then one row of supporting numbers.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison

DCard {
    id: root
    property string pluginId: "wellbeingInsights"
    property string leadLabel: ""
    property string leadIcon: ""
    property string leadValue: "—"
    property var leadDelta: null
    property string leadChangeText: ""
    property string metric: "screen_time"
    property string period: "day"
    property var basis: null
    property string comparisonText: ""
    property var trend: []
    property var formatTrendValue: value => String(value)
    // Supporting entries: {label, value, delta, changeText, detail}; detail replaces the change when there is none.
    property var metrics: []
    property Component accessory: null
    property Component footer: null
    property bool loading: false
    property string leadObjectName: ""
    // Shown in the lead badge when the number was measured but nothing earlier exists to compare with.
    property string missingComparisonText: ""
    readonly property bool showPercent: Comparison.hasPercent(basis, period)
    // A badge without a percentage only repeats the comparison line, so it shows only when that line is absent.
    readonly property bool showLeadBadge: showPercent && (leadDelta?.percent != null
        || comparisonText === "" && (leadDelta !== null && leadDelta !== undefined || missingComparisonText !== ""))
    readonly property bool inProgress: ["elapsed", "full_partial"].includes(Comparison.mode(basis, period))
    readonly property bool stacked: width < Theme.fontSizeMedium * 36
    readonly property int columns: Math.max(1, Math.min(metrics.length, Math.floor((width - pad * 2 + Theme.spacingL) / (Theme.fontSizeMedium * 10))))
    objectName: "digitalActivitySummaryBand"
    pad: Theme.spacingL
    radius: Theme.cornerRadius
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: content.implicitHeight + pad * 2
    Accessible.role: Accessible.Grouping
    Accessible.name: leadLabel + ", " + leadValue + (comparisonText ? ", " + comparisonText : "")

    Column {
        id: content
        width: parent.width
        spacing: Theme.spacingM

        Item {
            id: leadArea
            width: parent.width
            implicitHeight: root.stacked ? lead.implicitHeight + (trendBars.visible ? Theme.spacingM + trendBars.implicitHeight : 0)
                : Math.max(lead.implicitHeight, trendBars.visible ? trendBars.implicitHeight : 0)
            Column {
                id: lead
                objectName: root.leadObjectName
                readonly property string value: root.leadValue
                anchors.left: parent.left
                width: root.stacked || !trendBars.visible ? parent.width : Math.max(0, parent.width - trendBars.width - Theme.spacingXL)
                spacing: Theme.spacingXS
                Item {
                    width: parent.width
                    implicitHeight: Math.max(labelRow.implicitHeight, accessoryLoader.item?.implicitHeight ?? 0)
                    Row {
                        id: labelRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - (accessoryLoader.item ? accessoryLoader.width + Theme.spacingS : 0))
                        spacing: Theme.spacingXS
                        DIcon {
                            visible: root.leadIcon !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            name: root.leadIcon
                            size: Theme.iconSizeSmall
                            color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(0, parent.width - (root.leadIcon ? Theme.iconSizeSmall + Theme.spacingXS : 0))
                            text: root.leadLabel
                            color: Theme.withAlpha(Theme.surfaceText, 0.62)
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Theme.fontWeightMedium
                            elide: Text.ElideRight
                        }
                    }
                    Loader {
                        id: accessoryLoader
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        sourceComponent: root.accessory
                    }
                }
                StyledText {
                    objectName: "digitalActivitySummaryValue"
                    width: parent.width
                    text: root.loading && root.leadValue === "—" ? "…" : root.leadValue
                    font.pixelSize: Theme.fontSizeDisplay * 1.25
                    font.weight: Theme.fontWeightMedium
                    color: Theme.surfaceText
                    minimumPixelSize: Theme.fontSizeXLarge
                    fontSizeMode: Text.HorizontalFit
                    elide: Text.ElideRight
                }
                Flow {
                    width: parent.width
                    spacing: Theme.spacingS
                    visible: root.showLeadBadge || root.comparisonText !== ""
                    DeltaBadge {
                        id: comparisonBadge
                        visible: root.showLeadBadge
                        delta: root.leadDelta
                        metric: root.metric
                        period: root.period
                        changeText: root.leadChangeText
                        missingComparisonText: root.missingComparisonText || I18n.trFor(root.pluginId, "No comparison")
                    }
                    StyledText {
                        id: comparisonLine
                        objectName: "digitalActivitySummaryComparison"
                        height: root.showLeadBadge ? comparisonBadge.height : implicitHeight
                        verticalAlignment: Text.AlignVCenter
                        text: root.comparisonText
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                        width: Math.min(implicitWidth, parent.width)
                    }
                }
            }
            TrendBars {
                id: trendBars
                pluginId: root.pluginId
                // Plain geometry: toggling anchors between layouts can leave both edges attached.
                x: root.stacked ? 0 : parent.width - width
                y: root.stacked ? lead.implicitHeight + Theme.spacingM : parent.height - height
                width: root.stacked ? parent.width : implicitWidth
                height: implicitHeight
                entries: root.trend ?? []
                period: root.period
                inProgress: root.inProgress
                formatValue: root.formatTrendValue
            }
        }

        Rectangle {
            visible: root.metrics.length > 0
            width: parent.width
            height: Theme.outlineWidth
            color: Theme.withAlpha(Theme.outline, 0.22)
        }

        Grid {
            id: supporting
            visible: root.metrics.length > 0
            width: parent.width
            columns: root.columns
            columnSpacing: Theme.spacingL
            rowSpacing: Theme.spacingM
            readonly property real cellWidth: (width - (columns - 1) * columnSpacing) / columns
            Repeater {
                model: root.metrics
                delegate: Column {
                    id: cell
                    required property var modelData
                    objectName: modelData.objectName ?? ""
                    readonly property string value: modelData.value
                    readonly property string label: modelData.label
                    width: supporting.cellWidth
                    spacing: Theme.spacingXXS
                    Accessible.role: Accessible.StaticText
                    Accessible.name: modelData.label + ", " + modelData.value
                    StyledText {
                        width: parent.width
                        text: cell.modelData.label
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                    StyledText {
                        width: parent.width
                        text: cell.modelData.value
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeLarge + 2
                        font.weight: Theme.fontWeightMedium
                        minimumPixelSize: Theme.fontSizeMedium
                        fontSizeMode: Text.HorizontalFit
                        elide: Text.ElideRight
                    }
                    DeltaBadge {
                        plain: true
                        visible: root.showPercent && cell.modelData.delta?.percent != null && !cell.modelData.detail
                        width: Math.min(singleLineWidth, parent.width)
                        delta: cell.modelData.delta ?? null
                        changeText: cell.modelData.changeText ?? ""
                        metric: cell.modelData.metric ?? root.metric
                        period: root.period
                    }
                    StyledText {
                        visible: !!cell.modelData.detail
                        width: parent.width
                        text: cell.modelData.detail ?? ""
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Loader {
            width: parent.width
            active: root.footer !== null
            visible: active
            sourceComponent: root.footer
        }
    }
}
