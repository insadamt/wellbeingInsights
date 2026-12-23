// The mouse as a map: each button is as bright as its share of clicks. Pointing at one marks its row beside it.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.Common

Item {
    id: root
    objectName: "digitalActivityMouseIllustration"
    // Share of clicks (0..1) by button code.
    property var shares: ({})
    property string marked: ""
    signal pointed(string code)
    implicitWidth: 118
    implicitHeight: 168
    readonly property color outline: Theme.withAlpha(Theme.surfaceText, 0.34)
    function fill(code) { return Theme.withAlpha(Theme.surfaceText, marked === code ? 0.98 : 0.05 + 0.8 * Math.sqrt(shares[code] ?? 0)); }

    Item {
        width: 118
        height: 168
        anchors.centerIn: parent
        scale: Math.min(root.width / width, root.height / height)
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 1.4; strokeColor: root.outline; fillColor: Theme.withAlpha(Theme.surfaceText, 0.04)
                PathSvg { path: "M59 3 C28 3 8 26 8 60 L8 110 C8 144 30 165 59 165 C88 165 110 144 110 110 L110 60 C110 26 90 3 59 3 Z" }
            }
            ShapePath {
                strokeWidth: 1.2; strokeColor: root.outline; fillColor: root.fill("272")
                PathSvg { path: "M56 3.2 C28 5 8 27 8 60 L8 74 L56 74 Z" }
            }
            ShapePath {
                strokeWidth: 1.2; strokeColor: root.outline; fillColor: root.fill("273")
                PathSvg { path: "M62 3.2 C90 5 110 27 110 60 L110 74 L62 74 Z" }
            }
        }
        Rectangle { x: 52; y: 22; width: 14; height: 34; radius: 7; color: Qt.tint(Theme.surface, root.fill("274")); border.width: 1.2; border.color: root.outline }
        Repeater {
            model: [{code: "276", y: 82}, {code: "275", y: 102}]
            Rectangle { required property var modelData; x: 4; y: modelData.y; width: 7; height: 17; radius: 3; color: Qt.tint(Theme.surface, root.fill(modelData.code)); border.width: 1; border.color: root.outline }
        }
        Repeater {
            model: [{code: "272", x: 8, y: 4, w: 43, h: 70}, {code: "273", x: 67, y: 4, w: 43, h: 70}, {code: "274", x: 51, y: 18, w: 16, h: 42}, {code: "276", x: 0, y: 80, w: 16, h: 20}, {code: "275", x: 0, y: 101, w: 16, h: 20}]
            Item {
                id: zone
                required property var modelData
                x: modelData.x; y: modelData.y; width: modelData.w; height: modelData.h
                HoverHandler { onHoveredChanged: root.pointed(hovered ? zone.modelData.code : "") }
            }
        }
    }
}
