// Heading of one block on a page: name, optional count and note behind an info icon, and controls on the right.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

Item {
    id: root
    property string title: ""
    property string count: ""
    // Caveats live behind one icon; a page never explains itself in sentences.
    property string note: ""
    property string noteName: ""
    default property alias controls: controlRow.data
    implicitHeight: Math.max(heading.implicitHeight, controlRow.implicitHeight, Theme.buttonHeightXXS)
    Accessible.role: Accessible.Heading
    Accessible.name: title

    Row {
        id: heading
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        StyledText {
            horizontalAlignment: Text.AlignLeft
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, root.width - controlRow.width - Theme.spacingM - (countText.visible ? countText.width + parent.spacing : 0) - (hint.visible ? hint.width + parent.spacing : 0)))
            text: root.title
            font.pixelSize: Theme.fontSizeMedium + 1
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.NoWrap
        }
        Caption { id: countText; anchors.verticalCenter: parent.verticalCenter; visible: root.count !== ""; text: root.count }
        InfoHint { id: hint; objectName: root.noteName; anchors.verticalCenter: parent.verticalCenter; visible: root.note !== ""; note: root.note }
    }
    Row {
        id: controlRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
    }
}
