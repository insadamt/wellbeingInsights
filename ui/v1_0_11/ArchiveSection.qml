// Consistent archive form section; depends on DMS card surfaces and typography, with no custom colors.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets

Item {
    id: root
    property string title: ""
    property string description: ""
    default property alias fields: body.data
    implicitHeight: layout.implicitHeight + Theme.spacingM * 2
    height: implicitHeight
    DCard {
        id: card
        color: DCommon.Style.foregroundColor(DCommon.Style.surfaceContainerLow, card.floatingWindow)
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, 0.25)
        anchors.fill: parent
        Column {
            id: layout
            width: parent.width
            spacing: Theme.spacingM
            Column {
                width: parent.width
                visible: root.title !== "" || root.description !== ""
                spacing: Theme.spacingXS
                StyledText { width: parent.width; text: root.title; font.weight: Theme.fontWeightMedium; wrapMode: Text.WordWrap }
                StyledText { width: parent.width; visible: text !== ""; text: root.description; color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
            }
            Column { id: body; width: parent.width; spacing: Theme.spacingS }
        }
    }
}
