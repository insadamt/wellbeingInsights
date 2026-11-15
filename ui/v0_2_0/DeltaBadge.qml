// Signed comparison badge; depends on DMS theme roles and shared delta formatting.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

Rectangle {
    id: root
    property var delta: null
    property color foreground: delta?.seconds > 0 ? Theme.tertiary : Theme.primary
    readonly property bool available: delta?.seconds !== null && delta?.seconds !== undefined
    implicitWidth: labelMetrics.advanceWidth + Theme.fontSizeSmall + Theme.spacingXS + Theme.spacingS * 2
    implicitHeight: content.implicitHeight + Theme.spacingXS * 2
    radius: height / 2
    color: Theme.withAlpha(foreground, Theme.stateLayerFocus)
    Accessible.name: label.text

    TextMetrics { id: labelMetrics; text: label.text; font: label.font }

    Row {
        id: content
        anchors.centerIn: parent
        width: parent.width - Theme.spacingS * 2
        spacing: Theme.spacingXS
        DIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: !root.available ? "remove" : root.delta.seconds > 0 ? "north_east" : root.delta.seconds < 0 ? "south_east" : "east"
            size: Theme.fontSizeSmall
            color: root.available ? root.foreground : Theme.surfaceVariantText
        }
        StyledText {
            id: label
            width: content.width - Theme.fontSizeSmall - content.spacing
            text: Format.delta(root.delta)
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
            color: root.available ? root.foreground : Theme.surfaceVariantText
        }
    }
}
