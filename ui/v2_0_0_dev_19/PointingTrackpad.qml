// The touchpad as a map: its two click areas are as bright as their share of clicks.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common

Rectangle {
    id: root
    objectName: "digitalActivityTrackpadIllustration"
    property var shares: ({})
    property string marked: ""
    signal pointed(string code)
    implicitWidth: 190
    implicitHeight: 128
    radius: 12
    color: Theme.withAlpha(Theme.surfaceText, 0.05)
    border.width: 1.4
    border.color: Theme.withAlpha(Theme.surfaceText, 0.34)
    Row {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 4
        height: parent.height * 0.32
        spacing: 3
        Repeater {
            model: ["272", "273"]
            Rectangle {
                id: zone
                required property string modelData
                required property int index
                width: (parent.width - parent.spacing) / 2
                height: parent.height
                radius: 4
                bottomLeftRadius: index === 0 ? 9 : 4
                bottomRightRadius: index === 1 ? 9 : 4
                color: Theme.withAlpha(Theme.surfaceText, root.marked === modelData ? 0.98 : 0.07 + 0.8 * Math.sqrt(root.shares[modelData] ?? 0))
                HoverHandler { onHoveredChanged: root.pointed(hovered ? zone.modelData : "") }
            }
        }
    }
}
