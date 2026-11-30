// Neutral comparison tag separates time and percentage without judging usage changes; depends on DMS theme and coverage metadata.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Presentation.js" as Format

Rectangle {
    id: root
    property var delta: null
    property var comparison: null
    property string period: "day"
    property color foreground: Theme.surfaceVariantText
    property string metric: "screen_time"
    readonly property bool available: delta?.seconds !== null && delta?.seconds !== undefined
    readonly property bool changed: available && delta.seconds !== 0
    readonly property color ink: changed ? foreground : Theme.surfaceVariantText
    readonly property real horizontalPadding: Theme.spacingS
    readonly property real verticalPadding: Theme.spacingXS
    readonly property string timeText: available ? Format.deltaTime(delta, metric) : I18n.trFor("wellbeingInsights", "No comparison")
    readonly property bool hasPercentage: available && delta.percent != null
    readonly property string percentageText: hasPercentage ? Format.deltaPercent(delta) : ""
    readonly property string labelText: available ? Format.delta(delta, metric) : timeText
    readonly property string tooltipText: {
        let reason = "";
        if (comparison?.reason === "all_time")
            reason = I18n.trFor("wellbeingInsights", "All time has no previous period.");
        else if (comparison?.reason === "no_current_records")
            reason = I18n.trFor("wellbeingInsights", "No tracking data in the selected period.");
        else if (!available)
            reason = I18n.trFor("wellbeingInsights", "No records for the previous period.");
        else if (delta.percent === null || delta.percent === undefined)
            reason = I18n.trFor("wellbeingInsights", "The previous value is zero; a percentage cannot be calculated.");
        else {
            switch (period) {
            case "day": reason = I18n.trFor("wellbeingInsights", "Compared with the previous day."); break;
            case "week": reason = I18n.trFor("wellbeingInsights", "Compared with the previous week."); break;
            case "month": reason = I18n.trFor("wellbeingInsights", "Compared with the previous month."); break;
            case "year": reason = I18n.trFor("wellbeingInsights", "Compared with the previous year."); break;
            default: reason = I18n.trFor("wellbeingInsights", "Compared with the previous period.");
            }
        }
        const explanation = (available ? Format.delta(delta, metric) + "\n" : "") + reason;
        if (!comparison) return explanation;
        return explanation + "\n" + I18n.trFor("wellbeingInsights", "Recorded days: %1/%2 selected, %3/%4 previous.").arg(comparison.current_observed_days).arg(comparison.current_calendar_days).arg(comparison.previous_observed_days).arg(comparison.previous_calendar_days);
    }
    implicitWidth: timeGroup.implicitWidth + (hasPercentage ? content.spacing + percentage.implicitWidth : 0) + horizontalPadding * 2
    implicitHeight: content.implicitHeight + verticalPadding * 2
    radius: Math.min(height / 2, Theme.cornerRadius)
    color: Theme.withAlpha(ink, hover.hovered || activeFocus ? Theme.stateLayerFocus * 1.5 : Theme.stateLayerFocus * 0.75)
    border.width: activeFocus ? Theme.outlineWidth * 2 : Theme.outlineWidth
    border.color: Theme.withAlpha(ink, activeFocus ? 0.7 : hover.hovered ? 0.35 : 0.2)
    activeFocusOnTab: visible
    Accessible.role: Accessible.StaticText
    Accessible.name: labelText
    Accessible.description: tooltipText
    onActiveFocusChanged: { if (activeFocus) showTooltip(); else if (!hover.hovered) tooltip.hide(); }
    onVisibleChanged: if (!visible) tooltip.hide()

    function showTooltip() { tooltip.show(tooltipText, root, 0, 0, "top"); }
    Behavior on color { enabled: root.visible && !DCommon.Style.reduceMotion; ColorAnimation { duration: Theme.shortDuration } }
    DTooltipV2 { id: tooltip; multiline: true }
    HoverHandler { id: hover; onHoveredChanged: { if (hovered) root.showTooltip(); else if (!root.activeFocus) tooltip.hide(); } }

    // Keeping the percentage in its own group wraps whole values on narrow cards.
    Flow {
        id: content
        x: root.horizontalPadding
        y: root.verticalPadding
        width: Math.max(1, root.width - root.horizontalPadding * 2)
        spacing: Theme.spacingXS
        Item {
            id: timeGroup
            implicitWidth: Theme.iconSizeSmall + Theme.spacingXS + timeLabel.implicitWidth
            width: Math.min(implicitWidth, content.width)
            height: Math.max(Theme.iconSizeSmall, timeLabel.implicitHeight) + Theme.spacingXS
            DIcon {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                name: !root.available ? "info" : !root.changed ? "horizontal_rule" : root.delta.seconds > 0 ? "trending_up" : "trending_down"
                size: Theme.iconSizeSmall
                color: root.ink
            }
            StyledText {
                id: timeLabel
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(1, parent.width - Theme.iconSizeSmall - Theme.spacingXS)
                text: root.timeText
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.WrapAnywhere
                color: root.ink
            }
        }
        Rectangle {
            id: percentage
            visible: root.hasPercentage
            implicitWidth: percentLabel.implicitWidth + Theme.spacingS
            width: Math.min(implicitWidth, content.width)
            height: percentLabel.implicitHeight + Theme.spacingXS
            radius: Math.min(height / 2, Theme.cornerRadius)
            color: Theme.withAlpha(root.ink, Theme.stateLayerFocus)
            StyledText {
                id: percentLabel
                anchors.centerIn: parent
                width: Math.max(1, parent.width - Theme.spacingS)
                text: root.percentageText
                font.pixelSize: Theme.fontSizeSmall
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAnywhere
                color: root.ink
            }
        }
    }
}
