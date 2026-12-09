// Last-seven-periods bars beside a summary band's lead number; the current period is drawn in primary and marked when still in progress.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison

Item {
    id: root
    property string pluginId: "wellbeingInsights"
    // Entries: {start, end, value, observed}; oldest first, the last one is the selected period.
    property var entries: []
    property string period: "day"
    property bool inProgress: false
    property var formatValue: value => String(value)
    property real plotHeight: Theme.fontSizeMedium * 3.6
    readonly property real peak: Math.max(1, ...entries.map(entry => Math.max(0, entry.value || 0)))
    readonly property real barWidth: Math.max(10, Math.min(Theme.fontSizeMedium * 1.7,
        (width - (entries.length - 1) * bars.spacing) / Math.max(1, entries.length)))
    readonly property string caption: Comparison.trendCaption(text => I18n.trFor(pluginId, text), period)
    visible: entries.length > 1
    implicitWidth: entries.length * Theme.fontSizeMedium * 1.7 + Math.max(0, entries.length - 1) * bars.spacing
    implicitHeight: captionText.implicitHeight + Theme.spacingXS + plotHeight + Theme.spacingXS + labelsRow.implicitHeight
    Accessible.role: Accessible.Chart
    Accessible.name: caption + ": " + entries.map(entry => Comparison.barTitle(entry, period, Qt.locale()) + " " + formatValue(entry.value)).join(", ")

    DTooltipV2 { id: tooltip }

    StyledText {
        id: captionText
        anchors.right: parent.right
        text: root.caption
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
        font.pixelSize: Theme.fontSizeSmall
    }
    Row {
        id: bars
        anchors.top: captionText.bottom
        anchors.topMargin: Theme.spacingXS
        anchors.right: parent.right
        height: root.plotHeight
        spacing: Theme.spacingXS
        Repeater {
            model: root.entries
            delegate: Item {
                id: slot
                required property var modelData
                required property int index
                readonly property bool current: index === root.entries.length - 1
                readonly property real ratio: Math.max(0, modelData.value || 0) / root.peak
                width: root.barWidth
                height: bars.height
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    // A zero period keeps a sliver so the slot still reads as a measured day.
                    height: Math.max(Theme.outlineWidth * 2, parent.height * slot.ratio)
                    radius: Math.min(width / 3, Theme.cornerRadius / 2)
                    color: slot.current ? Theme.primary
                        : Theme.withAlpha(Theme.surfaceText, slotHover.hovered ? 0.45 : slot.modelData.observed === false ? 0.08 : 0.24)
                    opacity: slot.current && root.inProgress ? 0.72 : 1
                    border.width: slot.current && root.inProgress ? Theme.outlineWidth : 0
                    border.color: Theme.primary
                }
                HoverHandler {
                    id: slotHover
                    onHoveredChanged: {
                        if (hovered) tooltip.show(Comparison.barTitle(slot.modelData, root.period, Qt.locale()) + " · "
                            + root.formatValue(slot.modelData.value), slot, 0, 0, "top");
                        else tooltip.hide();
                    }
                }
            }
        }
    }
    Row {
        id: labelsRow
        anchors.top: bars.bottom
        anchors.topMargin: Theme.spacingXS
        anchors.right: parent.right
        spacing: bars.spacing
        Repeater {
            model: root.entries
            delegate: StyledText {
                required property var modelData
                required property int index
                width: root.barWidth
                horizontalAlignment: Text.AlignHCenter
                text: Comparison.barLabel(modelData, root.period, Qt.locale())
                color: index === root.entries.length - 1 ? Theme.surfaceText : Theme.withAlpha(Theme.surfaceText, 0.62)
                font.pixelSize: Theme.fontSizeSmall - 1
                font.weight: index === root.entries.length - 1 ? Theme.fontWeightMedium : Font.Normal
                elide: Text.ElideNone
                clip: true
            }
        }
    }
}
