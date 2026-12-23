// Secondary figures as aligned pairs: label, value and change, in one or two columns.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

Grid {
    id: root
    // {label, value, delta?, exact?, note?, objectName?}
    property var figures: []
    property bool fair: true
    property int widest: 2
    readonly property real cellWidth: (width - (columns - 1) * columnSpacing) / columns
    columns: width >= Theme.fontSizeMedium * 40 ? widest : 1
    columnSpacing: Theme.spacingXL * 2
    readonly property real changeRoom: fair ? room.of(figures.map(figure => figure.delta)) : 0
    ChangeRoom { id: room }
    Repeater {
        model: root.figures.length
        Item {
            id: line
            required property int index
            readonly property var figure: root.figures[index] ?? ({})
            objectName: figure.objectName ?? ""
            width: root.cellWidth
            height: Theme.fontSizeMedium * 2.7
            Accessible.role: Accessible.StaticText
            Accessible.name: (figure.label ?? "") + ", " + (figure.value ?? "")
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingXS
                Caption { anchors.verticalCenter: parent.verticalCenter; text: line.figure.label ?? ""; font.pixelSize: Theme.fontSizeSmall + 1 }
                InfoHint { anchors.verticalCenter: parent.verticalCenter; visible: note !== ""; note: line.figure.note ?? "" }
            }
            StyledText {
                anchors.right: change.left
                anchors.verticalCenter: parent.verticalCenter
                text: line.figure.value ?? ""
                font.features: ({tnum: 1})
                wrapMode: Text.NoWrap
            }
            Item {
                id: change
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.fontSizeMedium * root.changeRoom
                height: mark.height
                Change { id: mark; anchors.right: parent.right; visible: known && root.fair; delta: line.figure.delta ?? null; exact: line.figure.exact ?? "" }
            }
            Rectangle {
                visible: line.index < root.figures.length - root.columns
                anchors.bottom: parent.bottom
                width: parent.width
                height: Theme.outlineWidth
                color: Theme.withAlpha(Theme.surfaceText, Ink.line * 0.7)
            }
        }
    }
}
