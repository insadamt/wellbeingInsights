// Thin bar showing a share of its track. It grows in once, then moves between values; resizing the window never
// animates it. Depends on Settle.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import "Ink.js" as Ink

Rectangle {
    id: root
    property real level: 0
    property real strength: 0.88
    property color ink: Theme.surfaceText
    property bool tracked: true
    property bool animated: true
    property bool grown: false
    property real shown: grown ? Math.max(0, Math.min(1, level || 0)) : 0
    height: 4
    radius: height / 2
    color: tracked ? Theme.withAlpha(ink, Ink.raised) : "transparent"
    Component.onCompleted: grown = true
    Behavior on shown { enabled: root.animated && !DCommon.Style.reduceMotion; Settle {} }
    Rectangle { anchors.left: parent.left; width: parent.width * root.shown; height: parent.height; radius: parent.radius; color: Theme.withAlpha(root.ink, root.strength) }
}
