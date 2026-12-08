// Directional overview for relative scroll volume; unavailable directions stay dim.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.Common

Item {
    id: root
    objectName: "digitalActivityScrollIllustration"
    implicitWidth: 172
    implicitHeight: 142
    property var metrics: ({})
    property real maximum: 1
    function directionInk(key) {
        const amount = root.metrics?.[key];
        return Theme.withAlpha(Theme.surfaceText, amount == null ? 0.16 : 0.34 + 0.59 * Math.min(1, amount / root.maximum));
    }
    Item {
        width: 160; height: 128
        anchors.centerIn: parent
        scale: Math.min(root.width / width, root.height / height)
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeWidth: 2.5; strokeColor: root.directionInk("up"); capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                fillColor: "transparent"
                PathSvg { path: "M80 39 L80 8 M69 20 L80 8 L91 20" }
            }
            ShapePath {
                strokeWidth: 2.5; strokeColor: root.directionInk("down"); capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                fillColor: "transparent"
                PathSvg { path: "M80 89 L80 120 M69 108 L80 120 L91 108" }
            }
            ShapePath {
                strokeWidth: 2.5; strokeColor: root.directionInk("left"); capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                fillColor: "transparent"
                PathSvg { path: "M48 64 L9 64 M21 53 L9 64 L21 75" }
            }
            ShapePath {
                strokeWidth: 2.5; strokeColor: root.directionInk("right"); capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                fillColor: "transparent"
                PathSvg { path: "M112 64 L151 64 M139 53 L151 64 L139 75" }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: 38; height: 44; radius: 18
            color: Theme.withAlpha(Theme.surfaceText, 0.10)
            border.width: 1
            border.color: Theme.withAlpha(Theme.surfaceText, 0.29)
            Rectangle {
                anchors.centerIn: parent
                width: 13; height: 27; radius: 6
                color: Theme.withAlpha(Theme.surfaceText, 0.67)
            }
        }
    }
}
