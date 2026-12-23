// Picks one of a few app icons; the last tile can open a file.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

Flow {
    id: root
    // {id, app}
    property var choices: []
    property string value: ""
    property bool offersFile: false
    signal chosen(string id)
    signal fileRequested()
    spacing: Theme.spacingS
    component Tile: T.AbstractButton {
        id: tile
        property bool marked: false
        implicitWidth: Theme.buttonHeightM
        implicitHeight: Theme.buttonHeightM
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: Theme.cornerRadius * 0.7
            color: Theme.withAlpha(Theme.surfaceText, tile.down ? 0.14 : tile.hovered ? Ink.raised : Ink.fill)
            border.width: tile.marked ? 2 : 0
            border.color: Theme.primary
            FocusRing { visible: tile.visualFocus }
        }
    }
    Repeater {
        model: root.choices
        Tile {
            required property var modelData
            required property int index
            objectName: "wellbeingMergeIcon" + index
            marked: root.value === modelData.id
            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData.app.name ?? ""
            Accessible.checked: marked
            onClicked: root.chosen(modelData.id)
            contentItem: Item { ArchivedAppIcon { anchors.centerIn: parent; app: modelData.app; iconSize: Theme.iconSizeLarge } }
        }
    }
    Tile {
        objectName: "wellbeingChooseGroupImage"
        visible: root.offersFile
        Accessible.name: I18n.trFor("wellbeingInsights", "Choose an image")
        onClicked: root.fileRequested()
        contentItem: Item { DIcon { anchors.centerIn: parent; name: "add_photo_alternate"; size: Theme.iconSize; color: Theme.withAlpha(Theme.surfaceText, 0.85) } }
    }
}
