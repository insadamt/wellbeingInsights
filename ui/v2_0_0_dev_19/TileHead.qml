// First line of a dashboard tile: its name, and on the right what the pointer reads or the figure that sums it up.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

Item {
    id: root
    property string title: ""
    property string reading: ""
    property color ink: Theme.surfaceText
    property bool lit: false
    width: parent?.width ?? 0
    implicitHeight: name.implicitHeight
    StyledText { horizontalAlignment: Text.AlignLeft; id: name; anchors.left: parent.left; width: Math.min(implicitWidth, parent.width - (side.visible ? side.width + Theme.spacingS : 0)); text: root.title; color: root.ink; font.weight: Theme.fontWeightMedium; wrapMode: Text.NoWrap }
    Caption { id: side; anchors.right: parent.right; anchors.baseline: name.baseline; visible: text !== "" && name.implicitWidth + implicitWidth + Theme.spacingS <= parent.width; text: root.reading; color: Theme.withAlpha(root.ink, root.lit ? 1 : Ink.secondary); font.features: ({tnum: 1}) }
}
