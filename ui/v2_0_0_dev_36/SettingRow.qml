// One setting: what it is and how it stands on the left, its control on the right. A green dot means it is recording.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Tone.js" as Tone

Item {
    id: root
    property string text: ""
    property string detail: ""
    property string iconName: ""
    property bool live: false
    property bool fault: false
    property bool last: false
    default property alias controls: side.data
    width: parent?.width ?? 0
    implicitHeight: Math.max(Theme.buttonHeightS + Theme.spacingM, copy.implicitHeight + Theme.spacingM * 2)
    Accessible.role: Accessible.StaticText
    Accessible.name: text + (detail ? ", " + detail : "")

    DIcon { id: glyph; anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; name: root.iconName; size: Theme.iconSizeMedium; color: Theme.withAlpha(Theme.surfaceText, 0.85) }
    Column {
        id: copy
        anchors.left: glyph.right
        anchors.leftMargin: Theme.spacingM
        anchors.right: side.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: root.text; wrapMode: Text.NoWrap }
        Row {
            width: parent.width
            visible: root.detail !== ""
            spacing: Theme.spacingXS + 1
            Rectangle { id: dot; anchors.verticalCenter: parent.verticalCenter; visible: root.live || root.fault; width: 6; height: 6; radius: 3; color: root.fault ? Tone.caution(Theme) : Tone.decrease(Theme) }
            Caption { width: parent.width - (dot.visible ? dot.width + parent.spacing : 0); text: root.detail; textFormat: Text.PlainText; elide: Text.ElideMiddle; color: root.fault ? Tone.caution(Theme) : Theme.withAlpha(Theme.surfaceText, Ink.secondary) }
        }
    }
    Row { id: side; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.spacingS }
    Rectangle { visible: !root.last; anchors.bottom: parent.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line * 0.7) }
}
