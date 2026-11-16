// Wrapping comparison badge with coverage help; depends on DMS theme, tooltips, and query metadata.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

Rectangle {
    id: root
    property var delta: null
    property var comparison: null
    property color foreground: delta?.seconds > 0 ? Theme.tertiary : Theme.primary
    readonly property bool available: delta?.seconds !== null && delta?.seconds !== undefined
    readonly property string labelText: available ? Format.delta(delta) : I18n.trFor("wellbeingInsights", "No comparison")
    readonly property string tooltipText: {
        let reason = "";
        if (comparison?.reason === "all_time")
            reason = I18n.trFor("wellbeingInsights", "All time has no previous period.");
        else if (comparison?.reason === "no_current_records")
            reason = I18n.trFor("wellbeingInsights", "No recorded usage in the selected period.");
        else if (!available)
            reason = I18n.trFor("wellbeingInsights", "No records for the previous period.");
        else if (delta.percent === null)
            reason = I18n.trFor("wellbeingInsights", "The previous value is zero; a percentage cannot be calculated.");
        else
            reason = I18n.trFor("wellbeingInsights", "Change in recorded totals against the whole previous period.");
        if (!comparison)
            return reason;
        return (available ? Format.delta(delta) + "\n" : "") + reason + "\n" + I18n.trFor("wellbeingInsights", "Recorded days: %1/%2 selected, %3/%4 previous.").arg(comparison.current_observed_days).arg(comparison.current_calendar_days).arg(comparison.previous_observed_days).arg(comparison.previous_calendar_days);
    }
    implicitWidth: labelMetrics.advanceWidth + Theme.fontSizeSmall + Theme.spacingXS + Theme.spacingS * 2
    implicitHeight: Math.max(label.implicitHeight, Theme.fontSizeSmall) + Theme.spacingXS * 2
    radius: Math.min(height / 2, Theme.cornerRadius)
    color: Theme.withAlpha(available ? foreground : Theme.surfaceVariantText, Theme.stateLayerFocus)
    activeFocusOnTab: visible
    Accessible.name: labelText
    Accessible.description: tooltipText
    onActiveFocusChanged: { if (activeFocus) showTooltip(); else tooltip.hide(); }

    function showTooltip() { tooltip.show(tooltipText, root, 0, 0, "top"); }
    TextMetrics { id: labelMetrics; text: root.labelText; font: label.font }
    DTooltipV2 { id: tooltip; multiline: true }
    HoverHandler { onHoveredChanged: { if (hovered) root.showTooltip(); else if (!root.activeFocus) tooltip.hide(); } }
    DIcon {
        x: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        name: !root.available ? "info" : root.delta.seconds > 0 ? "north_east" : root.delta.seconds < 0 ? "south_east" : "east"
        size: Theme.fontSizeSmall
        color: root.available ? root.foreground : Theme.surfaceVariantText
    }
    StyledText {
        id: label
        x: Theme.spacingS + Theme.fontSizeSmall + Theme.spacingXS
        y: Theme.spacingXS
        width: Math.max(1, root.width - x - Theme.spacingS)
        text: root.labelText
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
        color: root.available ? root.foreground : Theme.surfaceVariantText
    }
}
