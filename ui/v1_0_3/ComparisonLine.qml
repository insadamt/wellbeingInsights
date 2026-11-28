// Plain comparison text and keyboard-accessible coverage details. Depends on DMS text styling and report metadata.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

StyledText {
    id: root
    property var delta: null
    property var comparison: null
    property string period: "day"
    readonly property bool available: delta?.seconds != null
    readonly property string change: delta?.seconds === 0 ? I18n.trFor("wellbeingInsights", "No change") : Format.delta(delta)
    readonly property string details: {
        if (!comparison) return "";
        const coverage = I18n.trFor("wellbeingInsights", "Recorded days: %1/%2 selected, %3/%4 previous.")
            .arg(comparison.current_observed_days).arg(comparison.current_calendar_days)
            .arg(comparison.previous_observed_days).arg(comparison.previous_calendar_days);
        if (!available || delta.percent != null) return coverage;
        return I18n.trFor("wellbeingInsights", "The previous value was zero, so there is no percentage change.") + "\n" + coverage;
    }
    text: {
        if (!available) {
            if (comparison?.reason === "no_current_records") return I18n.trFor("wellbeingInsights", "No usage recorded in this period");
            return comparison ? I18n.trFor("wellbeingInsights", "No previous usage records") : "";
        }
        switch (period) {
        case "day": return I18n.trFor("wellbeingInsights", "%1 vs previous day").arg(change);
        case "week": return I18n.trFor("wellbeingInsights", "%1 vs previous week").arg(change);
        case "month": return I18n.trFor("wellbeingInsights", "%1 vs previous month").arg(change);
        case "year": return I18n.trFor("wellbeingInsights", "%1 vs previous year").arg(change);
        default: return I18n.trFor("wellbeingInsights", "%1 vs previous period").arg(change);
        }
    }
    color: Theme.surfaceVariantText
    font.pixelSize: Theme.fontSizeMedium
    font.underline: activeFocus
    wrapMode: Text.Wrap
    activeFocusOnTab: visible && details !== ""
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Accessible.description: details
    onActiveFocusChanged: if (activeFocus) showDetails(); else if (!hover.hovered) tooltip.hide()
    onVisibleChanged: if (!visible) tooltip.hide()

    function showDetails() {
        if (details) tooltip.show(details, root, 0, 0, "top");
    }
    DTooltipV2 { id: tooltip; multiline: true }
    HoverHandler {
        id: hover
        onHoveredChanged: if (hovered) root.showDetails(); else if (!root.activeFocus) tooltip.hide()
    }
}
