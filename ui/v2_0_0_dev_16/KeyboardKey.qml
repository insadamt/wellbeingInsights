// Renders one keyboard heatmap cell with subtle keycap depth and accessible count inspection.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: root
    required property int code
    required property string legend
    property var count: null
    property real peak: 1
    property bool tabStop: false
    property string iconName: ""
    property bool selected: false
    readonly property real labelWidth: keyLabel.implicitWidth
    signal activated()
    signal move(int horizontal, int vertical)
    readonly property string detail: legend + " · " + (count === null ? I18n.trFor("wellbeingInsights", "No data") : Number(count).toLocaleString(Qt.locale(), "f", 0))
    readonly property real intensity: Math.min(1, Math.sqrt((count ?? 0) / peak))
    visible: code > 0
    implicitHeight: Math.max(30, Theme.fontSizeSmall * 2.4)
    radius: Math.min(Theme.cornerRadius, 5)
    color: intensity > 0 ? Qt.tint(Theme.surfaceContainerHigh, Theme.withAlpha(Theme.primary, 0.10 + intensity * 0.78)) : Theme.surfaceContainerHigh
    border.width: selected || activeFocus || hover.hovered ? 2 : 1
    border.color: selected || activeFocus || hover.hovered ? Theme.primary : Theme.withAlpha(Theme.outline, 0.4)
    activeFocusOnTab: visible && tabStop
    Accessible.role: Accessible.Button
    Accessible.onPressAction: activated()
    Accessible.name: detail

    DIcon {
        id: keyIcon
        visible: root.iconName.length > 0
        name: root.iconName
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        size: 13
        color: keyLabel.color
    }
    StyledText {
        id: keyLabel
        anchors.fill: parent
        anchors.leftMargin: keyIcon.visible ? 22 : 2
        anchors.rightMargin: 2
        anchors.bottomMargin: 0
        text: root.legend
        font.pixelSize: Math.max(10, Theme.fontSizeSmall - (keyIcon.visible ? 0 : 1))
        font.weight: Theme.fontWeightMedium
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        minimumPixelSize: 8
        fontSizeMode: Text.HorizontalFit
        elide: Text.ElideRight
        color: {
            if (root.intensity < 0.35) return Theme.surfaceText;
            const surface = root.color;
            const lightness = surface.r * 0.299 + surface.g * 0.587 + surface.b * 0.114;
            return lightness > 0.57 ? "#161616" : "#FFFFFF";
        }
    }
    DTooltipV2 { id: tooltip }
    HoverHandler {
        id: hover
        onHoveredChanged: if (hovered) tooltip.show(root.detail, root, 0, 0, "top"); else if (!root.activeFocus) tooltip.hide()
    }
    TapHandler { onTapped: { root.forceActiveFocus(Qt.MouseFocusReason); root.activated(); } }
    Keys.onSpacePressed: root.activated()
    Keys.onReturnPressed: root.activated()
    onActiveFocusChanged: if (activeFocus) tooltip.show(detail, root, 0, 0, "top"); else if (!hover.hovered) tooltip.hide()
    onVisibleChanged: if (!visible) tooltip.hide()
    Keys.onLeftPressed: root.move(-1, 0)
    Keys.onRightPressed: root.move(1, 0)
    Keys.onUpPressed: root.move(0, -1)
    Keys.onDownPressed: root.move(0, 1)
}
