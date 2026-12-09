// Shared percentage badge with the exact change on hover or keyboard focus.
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
    property string changeText: ""
    property string missingComparisonText: I18n.trFor("wellbeingInsights", "No comparison")
    property string metric: "screen_time"
    // Plain badges sit inside summary rows, where a filled pill on every number would compete with the lead.
    property bool plain: false
    readonly property bool available: delta?.seconds !== null && delta?.seconds !== undefined
    readonly property bool hasBaseline: available && delta.percent != null
    readonly property bool changed: available && delta.seconds !== 0
    readonly property bool showTrend: hasBaseline && changed
    readonly property bool darkSurface: (Theme.surfaceContainerHigh.r * 0.299 + Theme.surfaceContainerHigh.g * 0.587 + Theme.surfaceContainerHigh.b * 0.114) < 0.5
    property color decreaseColor: darkSurface ? "#66BB6A" : "#1B7A37"
    property color increaseColor: Theme.error
    readonly property color ink: !showTrend ? Theme.withAlpha(Theme.surfaceText, 0.62) : delta.seconds < 0 ? decreaseColor : increaseColor
    readonly property real horizontalPadding: plain ? 0 : Theme.spacingS
    readonly property real verticalPadding: plain ? 0 : Theme.spacingXS
    objectName: "digitalActivityDeltaBadge"
    readonly property string labelText: {
        if (!available) return missingComparisonText;
        if (!changed) return I18n.trFor("wellbeingInsights", "No change");
        return hasBaseline ? Format.deltaPercent(delta) : I18n.trFor("wellbeingInsights", "No baseline");
    }
    readonly property string tooltipText: available ? changeText || Format.deltaTime(delta, metric) : ""
    readonly property real singleLineWidth: Math.ceil(label.implicitWidth + horizontalPadding * 2
        + Theme.iconSizeSmall + Theme.spacingXS) + 2
    implicitWidth: singleLineWidth
    implicitHeight: Math.max(label.implicitHeight, Theme.iconSizeSmall) + verticalPadding * 2
    radius: Math.min(height / 2, Theme.cornerRadius)
    color: plain ? "transparent" : Theme.withAlpha(ink, hover.hovered || activeFocus ? 0.22 : root.showTrend ? 0.13 : 0.08)
    border.width: activeFocus ? Theme.outlineWidth * 2 : plain ? 0 : Theme.outlineWidth
    border.color: Theme.withAlpha(ink, activeFocus ? 0.75 : hover.hovered ? 0.45 : root.showTrend ? 0.28 : 0.18)
    activeFocusOnTab: visible
    Accessible.role: Accessible.StaticText
    Accessible.name: labelText
    Accessible.description: tooltipText
    onActiveFocusChanged: { if (activeFocus) showTooltip(); else if (!hover.hovered) tooltip.hide(); }
    onVisibleChanged: if (!visible) tooltip.hide()

    function showTooltip() { if (tooltipText) tooltip.show(tooltipText, root, 0, 0, "top"); }
    Behavior on color { enabled: root.visible && !DCommon.Style.reduceMotion; ColorAnimation { duration: Theme.shortDuration } }
    DTooltipV2 { id: tooltip }
    HoverHandler { id: hover; onHoveredChanged: { if (hovered) root.showTooltip(); else if (!root.activeFocus) tooltip.hide(); } }

    DIcon {
        id: trendIcon
        anchors.left: parent.left
        anchors.leftMargin: root.horizontalPadding
        anchors.verticalCenter: parent.verticalCenter
        name: !root.available ? "info" : !root.showTrend ? "horizontal_rule" : root.delta.seconds > 0 ? "trending_up" : "trending_down"
        size: Theme.iconSizeSmall
        color: root.ink
    }
    StyledText {
        id: label
        anchors.left: trendIcon.right
        anchors.leftMargin: Theme.spacingXS
        anchors.right: parent.right
        anchors.rightMargin: root.horizontalPadding
        anchors.verticalCenter: parent.verticalCenter
        text: root.labelText
        font.pixelSize: Theme.fontSizeSmall
        font.weight: Theme.fontWeightMedium
        color: root.ink
        wrapMode: Text.WordWrap
    }
}
