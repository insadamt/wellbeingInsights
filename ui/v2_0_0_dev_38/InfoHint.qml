// Small icon that explains a figure on hover or keyboard focus; the note is also its accessible name.
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

T.Control {
    id: root
    property string note: ""
    property string iconName: "info"
    property color tint: Theme.withAlpha(Theme.surfaceText, hovered || visualFocus ? 1 : Ink.secondary)
    readonly property bool explaining: visible && note !== "" && (hovered || visualFocus)
    implicitWidth: Theme.iconSizeSmall + 2
    implicitHeight: Theme.iconSizeSmall + 2
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.role: Accessible.StaticText
    Accessible.name: note
    onExplainingChanged: explaining ? tip.show(note, root, 0, 0, "top") : tip.hide()
    contentItem: Item {
        DIcon { anchors.centerIn: parent; name: root.iconName; size: Theme.iconSizeSmall; color: root.tint }
        FocusRing { visible: root.visualFocus; radius: width / 2 }
        DTooltipV2 { id: tip; multiline: true }
    }
}
