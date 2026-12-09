// Small neutral label pill for AI Activity: account owner, agents, an ongoing period, or what kind of
// estimate a cost is. Neutral on purpose: these are facts, not good or bad states.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: root
    property string text: ""
    property string iconName: ""
    property bool accent: false
    implicitWidth: row.implicitWidth + Theme.spacingS * 2
    implicitHeight: Math.max(label.implicitHeight + Theme.spacingXS, Theme.iconSizeSmall + Theme.spacingXS)
    radius: height / 2
    color: accent ? Theme.withAlpha(Theme.primary, 0.16) : Theme.withAlpha(Theme.surfaceText, 0.08)
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.spacingXS
        DIcon {
            visible: root.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: root.iconName
            size: Theme.fontSizeMedium
            color: label.color
        }
        StyledText {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Theme.fontWeightMedium
            color: root.accent ? Theme.primary : Theme.surfaceVariantText
        }
    }
}
