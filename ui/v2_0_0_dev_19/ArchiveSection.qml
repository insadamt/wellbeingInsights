// Consistent archive form section; depends on DMS card surfaces and typography, with no custom colors.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets

Item {
    id: root
    property bool compact: false
    property string title: ""
    property string description: ""
    default property alias fields: body.data
    implicitHeight: layout.implicitHeight + Theme.spacingM * 2
    height: implicitHeight
    DCard {
        id: card
        restRadius: root.compact ? Math.min(8, Theme.cornerRadius) : DCommon.Style.cornerRadiusM
        Accessible.name: root.compact ? root.title : ""
        color: DCommon.Style.foregroundColor(DCommon.Style.surfaceContainerLow, card.floatingWindow)
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, 0.25)
        anchors.fill: parent
        Column {
            id: layout
            width: parent.width
            spacing: root.compact ? Theme.spacingS : Theme.spacingM
            Column {
                width: parent.width
                visible: root.title !== "" || root.description !== ""
                spacing: Theme.spacingXS
                StyledText { width: parent.width; visible: text !== ""; text: root.title; font.weight: Theme.fontWeightMedium; wrapMode: Text.WordWrap }
                StyledText { width: parent.width; visible: text !== ""; text: root.description; color: Theme.withAlpha(Theme.surfaceText, 0.62); wrapMode: Text.WordWrap }
            }
            Column { id: body; width: parent.width; spacing: Theme.spacingS }
        }
    }
}
