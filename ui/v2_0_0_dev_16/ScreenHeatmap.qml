// Displays aggregated click, cursor movement, or presence cells in the panel's native orientation.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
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
    implicitHeight: body.height + pad * 2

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
        StyledText { text: root.tr("Cursor heatmap"); font.weight: Theme.fontWeightMedium }

        DDropdown {
            visible: root.screens.length > 1
            width: parent.width
            text: root.tr("Screen")
            focusPolicy: Qt.StrongFocus
            options: root.screens.map(screen => screen.name + " · " + screen.connector)
            optionValues: root.screens.map(screen => screen.id)
            currentValue: root.screenId
            onValueChanged: id => root.screenRequested(id)
        }

        DDropdown {
            objectName: "digitalActivityHeatmapMetric"
            width: parent.width
            text: root.tr("Heatmap metric")
            focusPolicy: Qt.StrongFocus
            options: [root.tr("Clicks"), root.tr("Movement"), root.tr("Presence")]
            optionValues: ["click", "movement", "presence"]
            currentValue: root.metric
            onValueChanged: value => root.metric = value
        }

        StyledText {
            visible: root.peak === 0
            text: root.tr("No heatmap activity for this period")
            color: Theme.surfaceVariantText
            width: parent.width
            wrapMode: Text.WordWrap
        }

        Grid {
            id: cells
            visible: root.peak > 0
            readonly property real aspect: root.panel?.width && root.panel?.height ? root.panel.width / root.panel.height : 1.5
            readonly property real plotHeight: Math.min(300, width / Math.max(0.5, aspect))
            width: Math.min(parent.width, 520)
            height: plotHeight
            columns: 12
            rows: 8
            spacing: 2
            activeFocusOnTab: visible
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
                    color: value > 0 ? Theme.withAlpha(Theme.primary, 0.16 + 0.84 * Math.sqrt(value / root.peak)) : Theme.surfaceContainerHighest
                    border.width: cells.activeFocus && root.cell === index ? Theme.outlineWidth * 2 : 0
                    border.color: Theme.surfaceText
                    DTooltipV2 { id: tip }
                    HoverHandler {
                        onHoveredChanged: if (hovered) tip.show(root.describe(cell.index), cell, 0, 0, "top"); else tip.hide()
                    }
                }
            }
        }

        StyledText {
            visible: cells.visible && cells.activeFocus
            text: root.describe(root.cell)
            color: Theme.surfaceVariantText
        }
    }
}
