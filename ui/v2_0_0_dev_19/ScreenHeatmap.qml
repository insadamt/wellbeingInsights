// Displays aggregated click, cursor movement, or presence cells in the panel's native orientation.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
    objectName: "digitalActivityScreenHeatmap"
    property var screens: []
    property string screenId: ""
    property var gridValues: ({})
    property string metric: "click"
    property var formatValue
    signal screenRequested(string id)
    readonly property var values: gridValues[metric] ?? []
    readonly property real peak: Math.max(0, ...values)
    readonly property var panel: screens.find(item => item.id === screenId)
    property int cell: 0
    visible: !!panel
    implicitHeight: body.implicitHeight + pad * 2
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function describe(index) {
        const value = values[index] ?? 0;
        return tr("Row %1, column %2").arg(Math.floor(index / 12) + 1).arg(index % 12 + 1)
            + " · " + formatValue(value, metric === "movement" ? "px" : metric === "presence" ? "time" : "");
    }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingM
        Flow {
            id: heatHeader
            width: parent.width
            spacing: Theme.spacingS
            Column {
                width: heatHeader.width >= 440 ? heatHeader.width - heatMetric.width - heatHeader.spacing : heatHeader.width
                spacing: Theme.spacingXS
                StyledText { text: root.tr("Cursor heatmap"); font.weight: Theme.fontWeightMedium }
                StyledText {
                    width: parent.width
                    text: root.tr(root.metric === "movement" ? "Cursor movement across the screen"
                        : root.metric === "presence" ? "Cursor presence across the screen" : "Click intensity across the screen")
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }
            }
            DDropdown {
                id: heatMetric
                objectName: "digitalActivityHeatmapMetric"
                width: Math.min(164, heatHeader.width)
                dropdownWidth: width
                text: ""
                focusPolicy: Qt.StrongFocus
                options: [root.tr("Clicks"), root.tr("Movement"), root.tr("Presence")]
                optionValues: ["click", "movement", "presence"]
                currentValue: root.metric
                onValueChanged: value => root.metric = value
            }
        }

        DDropdown {
            visible: root.screens.length > 1
            width: Math.min(248, parent.width)
            dropdownWidth: width
            text: ""
            focusPolicy: Qt.StrongFocus
            options: root.screens.map(screen => (screen.label || screen.name) + " · " + screen.connector)
            optionValues: root.screens.map(screen => screen.id)
            currentValue: root.screenId
            onValueChanged: id => root.screenRequested(id)
        }

        StyledText {
            visible: root.peak === 0
            text: root.tr("No heatmap activity for this period")
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            width: parent.width
            wrapMode: Text.WordWrap
        }

        Column {
            id: monitor
            objectName: "digitalActivityScreenMonitor"
            readonly property real aspect: root.panel?.width && root.panel?.height
                ? Math.max(0.5, Math.min(3.5, root.panel.width / root.panel.height)) : 1.6
            width: Math.min(parent.width, 500, 260 * aspect + 16)
            anchors.horizontalCenter: parent.horizontalCenter

            Rectangle {
                id: bezel
                width: parent.width
                height: Math.max(80, (width - 16) / monitor.aspect + 16)
                radius: 11
                color: Qt.tint(Theme.surface, Theme.withAlpha(Theme.surfaceText, 0.12))
                border.width: Theme.outlineWidth
                border.color: Theme.withAlpha(Theme.surfaceText, 0.28)
                Grid {
                    id: cells
                    objectName: "digitalActivityScreenHeatmapCells"
                    anchors.fill: parent
                    anchors.margins: 8
                    columns: 12
                    rows: 8
                    spacing: 2
                    activeFocusOnTab: visible && root.peak > 0
                    Accessible.name: root.describe(root.cell)
                    Keys.onLeftPressed: root.cell = Math.max(0, root.cell - 1)
                    Keys.onRightPressed: root.cell = Math.min(95, root.cell + 1)
                    Keys.onUpPressed: root.cell = Math.max(0, root.cell - 12)
                    Keys.onDownPressed: root.cell = Math.min(95, root.cell + 12)

                    Repeater {
                        model: 96
                        Rectangle {
                            id: cell
                            required property int index
                            readonly property real value: root.values[index] ?? 0
                            width: Math.max(1, (cells.width - 11 * cells.spacing) / 12)
                            height: Math.max(1, (cells.height - 7 * cells.spacing) / 8)
                            radius: Math.min(height / 5, 4)
                            color: value > 0 ? Theme.withAlpha(Theme.surfaceText, 0.20 + 0.75 * Math.sqrt(value / root.peak))
                                : Theme.withAlpha(Theme.surface, 0.76)
                            border.width: cells.activeFocus && root.cell === index ? Theme.outlineWidth * 2 : 0
                            border.color: Theme.surfaceText
                            DTooltipV2 { id: tip }
                            HoverHandler {
                                onHoveredChanged: if (hovered) tip.show(root.describe(cell.index), cell, 0, 0, "top"); else tip.hide()
                            }
                        }
                    }
                }

            }
            Rectangle {
                width: Math.min(46, monitor.width * 0.18); height: 13
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.withAlpha(Theme.surfaceText, 0.21)
            }
            Rectangle {
                width: Math.min(104, monitor.width * 0.38); height: 6; radius: 3
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.withAlpha(Theme.surfaceText, 0.29)
            }
        }

        StyledText {
            visible: cells.visible && cells.activeFocus
            text: root.describe(root.cell)
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
        }
        Rectangle {
            width: parent.width
            height: Theme.outlineWidth
            color: Theme.withAlpha(Theme.outline, 0.25)
        }
        ScreenSpecifications {
            objectName: "digitalActivityScreenHeatmapSpecifications"
            width: parent.width
            screens: root.panel ? [root.panel] : []
            embedded: true
        }
    }
}
