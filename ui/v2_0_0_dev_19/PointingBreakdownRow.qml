// Native button or direction label, relative bar, and shared comparison badge.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property string label: ""
    property string value: ""
    property string period: ""
    property string changeText: ""
    property string shareText: ""
    property string iconName: ""
    property var delta: null
    property real share: 0
    property bool selectable: false
    property bool selected: false
    readonly property bool showBadge: period !== "all" && value !== "—"
    signal clicked
    spacing: Theme.spacingXS
    Accessible.name: label + ", " + value

    Item {
        width: parent.width
        height: Math.max(root.selectable ? labelButton.height : caption.implicitHeight, amount.implicitHeight)
        DButton {
            id: labelButton
            objectName: "digitalActivityPointingButtonPick"
            visible: root.selectable
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            maximumWidth: Math.max(0, amount.x - Theme.spacingS)
            text: root.label
            variant: root.selected ? "tonal" : "text"
            buttonHeight: Theme.buttonHeightXS
            onClicked: root.clicked()
        }
        DIcon {
            id: icon
            visible: !root.selectable && root.iconName !== ""
            name: root.iconName
            size: Theme.iconSizeSmall
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }
        StyledText {
            id: caption
            visible: !root.selectable
            x: icon.visible ? icon.width + Theme.spacingXS : 0
            width: Math.max(0, amount.x - x - Theme.spacingS)
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            elide: Text.ElideRight
        }
        StyledText {
            id: amount
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width * 0.44)
            horizontalAlignment: Text.AlignRight
            text: root.value
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Theme.fontWeightMedium
            elide: Text.ElideRight
        }
    }
    Rectangle {
        width: parent.width; height: 3; radius: 2
        color: Theme.withAlpha(Theme.surfaceText, 0.13)
        Rectangle {
            height: parent.height
            width: Math.min(parent.width, Math.max(0, parent.width * root.share))
            radius: 2
            color: root.selected ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.75)
        }
    }
    Item {
        visible: root.shareText !== "" || root.showBadge
        width: parent.width
        height: Math.max(shareText.visible ? shareText.implicitHeight : 0, badge.visible ? badge.implicitHeight : 0)
        StyledText {
            id: shareText
            width: Math.max(0, parent.width - (badge.visible ? badge.width + Theme.spacingS : 0))
            anchors.verticalCenter: parent.verticalCenter
            text: root.shareText
            visible: text !== ""
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            elide: Text.ElideRight
        }
        DeltaBadge {
            id: badge
            visible: root.showBadge
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(singleLineWidth, parent.width)
            height: implicitHeight
            delta: root.delta
            changeText: root.changeText
            missingComparisonText: I18n.trFor("wellbeingInsights", "No baseline")
            period: root.period
        }
    }
}
