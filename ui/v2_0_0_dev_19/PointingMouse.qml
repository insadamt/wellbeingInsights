// Shows per-button counts and the selected button's share directly on the mouse.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root
    objectName: "digitalActivityMouseIllustration"
    implicitWidth: 172
    implicitHeight: 192
    property string selected: "272"
    property string leftCount: ""
    property string rightCount: ""
    property string shareText: ""
    property string selectedLabel: ""
    signal buttonSelected(string code)
    readonly property color outline: Theme.withAlpha(Theme.surfaceText, 0.31)
    function fill(code) {
        return Theme.withAlpha(Theme.surfaceText, root.selected === code ? 0.85 : 0.14);
    }

    Item {
        id: mouse
        width: 108
        height: 116
        anchors.centerIn: parent
        scale: Math.min(root.width / width, root.height / height)
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeWidth: 1.3; strokeColor: root.outline
                fillColor: Theme.withAlpha(Theme.surfaceText, 0.045)
                PathSvg { path: "M54 4 C32 4 14 22 14 44 L14 74 C14 99 32 112 54 112 C76 112 94 99 94 74 L94 44 C94 22 76 4 54 4 Z" }
            }
            ShapePath {
                strokeWidth: 1; strokeColor: root.outline
                fillColor: root.fill("272")
                PathSvg { path: "M54 4 C32 4 14 22 14 44 L14 51 L54 51 Z" }
            }
            ShapePath {
                strokeWidth: 1; strokeColor: root.outline
                fillColor: root.fill("273")
                PathSvg { path: "M54 4 C76 4 94 22 94 44 L94 51 L54 51 Z" }
            }
        }
        Rectangle {
            x: 49; y: 17; width: 10; height: 25; radius: width / 2
            color: root.selected === "274" ? Theme.surfaceText : Theme.surfaceContainerHigh
            border.width: 1
            border.color: root.outline
        }
        Repeater {
            model: [{code: "272", x: 16, count: root.leftCount}, {code: "273", x: 58, count: root.rightCount}]
            StyledText {
                required property var modelData
                x: modelData.x; y: 30
                width: 32; height: 17
                text: modelData.count
                color: root.selected === modelData.code ? Theme.surface : Theme.surfaceText
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: 11
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 6
                elide: Text.ElideRight
            }
        }
        Column {
            x: 19; y: 62
            width: 70
            spacing: 1
            StyledText {
                objectName: "digitalActivityMouseSelectedShare"
                width: parent.width
                text: root.shareText
                color: Theme.surfaceText
                font.pixelSize: 18
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            StyledText {
                width: parent.width
                text: root.selectedLabel
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                font.pixelSize: 9
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
        Repeater {
            model: [{code: "272", x: 14, width: 34}, {code: "273", x: 60, width: 34}, {code: "274", x: 48, width: 12}]
            MouseArea {
                required property var modelData
                x: modelData.x; y: 8
                width: modelData.width; height: 43
                cursorShape: Qt.PointingHandCursor
                onClicked: root.buttonSelected(modelData.code)
            }
        }
    }
}
