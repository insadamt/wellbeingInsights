// Plots keyboard totals with Y-axis scale, gridlines, hover state, and empty-state guidance.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
    objectName: "digitalActivityKeyboardTrend"
    property var points: []
    property Component headerAction
    property bool showMetricSubtitle: false
    property string metricLabel: ""
    property string emptyText: I18n.trFor("wellbeingInsights", "No keyboard activity recorded for this period")
    property var displayValue: value => Number(value).toLocaleString(Qt.locale(), "f", 0)
    property real minimumPeak: 1
    property bool hourly: false
    readonly property string bucketLabel: hourly ? I18n.trFor("wellbeingInsights", "Hourly")
        : points[0]?.label?.length === 4 ? I18n.trFor("wellbeingInsights", "Yearly activity")
        : points[0]?.label?.length === 7 ? I18n.trFor("wellbeingInsights", "Monthly activity")
        : I18n.trFor("wellbeingInsights", "Daily activity")
    readonly property bool hasData: points.some(point => point.value !== null && point.value !== undefined)
    readonly property real rawPeak: Math.max(minimumPeak, ...points.map(point => point.value ?? 0))
    readonly property real peak: {
        const step = Math.pow(10, Math.floor(Math.log10(rawPeak)));
        return Math.max(minimumPeak, Math.ceil(rawPeak / step) * step);
    }
    readonly property real yAxisWidth: 48
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: Theme.fontSizeMedium * 10 + pad * 2

    Column {
        width: parent.width
        height: parent.height
        spacing: Theme.spacingS
        Item {
            width: parent.width
            height: Math.max(headline.implicitHeight, headerControl.active ? headerControl.implicitHeight : unitLabel.implicitHeight)
            Column {
                id: headline
                width: Math.max(0, parent.width - (headerControl.active ? headerControl.width : unitLabel.width) - Theme.spacingS)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingXS
                StyledText {
                    width: parent.width
                    text: I18n.trFor("wellbeingInsights", "Activity over time")
                    color: root.contentColor
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                StyledText {
                    visible: root.showMetricSubtitle
                    width: parent.width
                    text: [root.metricLabel, root.bucketLabel].filter(Boolean).join(" · ")
                    color: root.mutedColor
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }
            }
            StyledText {
                id: unitLabel
                visible: !headerControl.active
                anchors.right: parent.right
                width: Math.min(implicitWidth, parent.width * 0.46)
                text: root.bucketLabel
                color: root.mutedColor
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
            Loader {
                id: headerControl
                width: Math.min(170, parent.width * 0.54)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                active: root.headerAction !== null
                sourceComponent: root.headerAction
            }
        }
        Item {
            width: parent.width
            height: Math.max(0, parent.height - headline.parent.height - parent.spacing)
            StyledText {
                anchors.centerIn: parent
                visible: !root.hasData
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.emptyText
                color: root.mutedColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
            Item {
                anchors.fill: parent
                anchors.topMargin: Theme.spacingXS
                visible: root.hasData
                readonly property real plotHeight: Math.max(1, height - axisMeasure.implicitHeight - Theme.spacingXS)
                StyledText { id: axisMeasure; visible: false; text: "00"; font.pixelSize: Theme.fontSizeSmall }
                Repeater {
                    model: 3
                    Item {
                        required property int index
                        y: index * (parent.plotHeight / 2)
                        width: parent.width
                        height: 1
                        StyledText {
                            x: 0
                            y: -height / 2
                            width: root.yAxisWidth - Theme.spacingS
                            horizontalAlignment: Text.AlignRight
                            text: root.displayValue(root.peak * (1 - index / 2))
                            font.pixelSize: Theme.fontSizeSmall
                            color: root.mutedColor
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            x: root.yAxisWidth
                            width: Math.max(0, parent.width - root.yAxisWidth)
                            height: Theme.outlineWidth
                            color: Theme.withAlpha(Theme.outline, index === 2 ? 0.3 : 0.16)
                        }
                    }
                }
                ListView {
                    id: graph
                    anchors.left: parent.left
                    anchors.leftMargin: root.yAxisWidth
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    clip: true
                    orientation: ListView.Horizontal
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationEnabled: true
                    activeFocusOnTab: count > 0
                    model: root.points
                    Accessible.name: I18n.trFor("wellbeingInsights", "Activity over time")
                    delegate: Item {
                        id: tick
                        required property var modelData
                        required property int index
                        readonly property bool measured: modelData.value !== null && modelData.value !== undefined
                        readonly property string description: modelData.label + " · " + (measured
                            ? root.displayValue(modelData.value) : I18n.trFor("wellbeingInsights", "No data"))
                        Accessible.name: description
                        width: Math.max(graph.count <= 31 ? 1 : 18, graph.width / Math.max(1, graph.count))
                        height: graph.height
                        Rectangle {
                            width: Math.max(1, Math.min(24, parent.width * 0.72))
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: tick.measured ? Math.max(2, (parent.height - axis.implicitHeight - Theme.spacingXS - 2) * tick.modelData.value / root.peak) : 0
                            anchors.bottom: axis.top
                            anchors.bottomMargin: Theme.spacingXS
                            radius: Math.min(width / 2, 4)
                            color: hoverHandler.hovered || (graph.activeFocus && graph.currentIndex === tick.index)
                                ? root.accentColor : Theme.withAlpha(root.accentColor, 0.72)
                        }
                        StyledText {
                            id: axis
                            anchors.bottom: parent.bottom
                            width: Math.min(48, graph.width)
                            x: Math.max(-tick.x, Math.min((tick.width - width) / 2, graph.contentWidth - tick.x - width))
                            horizontalAlignment: Text.AlignHCenter
                            text: tick.modelData.label.length === 10 ? tick.modelData.label.slice(-2) : tick.modelData.label
                            visible: {
                                const interval = Math.max(1, Math.ceil((root.hourly ? 47 : 35) / tick.width));
                                const last = graph.count - 1;
                                return tick.index === last || (tick.index % interval === 0 && last - tick.index >= interval);
                            }
                            font.pixelSize: Theme.fontSizeSmall
                            color: root.mutedColor
                            elide: Text.ElideRight
                        }
                        DTooltipV2 { id: tip }
                        HoverHandler {
                            id: hoverHandler
                            onHoveredChanged: if (hovered) tip.show(tick.description, tick, 0, 0, "top"); else tip.hide()
                        }
                        Connections {
                            target: graph
                            function onCurrentIndexChanged() { if (graph.activeFocus && graph.currentIndex === tick.index) tip.show(tick.description, tick, 0, 0, "top"); else tip.hide(); }
                            function onActiveFocusChanged() { if (graph.activeFocus && graph.currentIndex === tick.index) tip.show(tick.description, tick, 0, 0, "top"); else tip.hide(); }
                        }
                    }
                }
            }
        }
    }
}
