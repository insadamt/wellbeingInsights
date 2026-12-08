// Uses the native DMS list item for Network links, with the same compact geometry for report rows.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format

Item {
    id: root
    property string label: ""
    property string subtitle: ""
    property string value: ""
    property var traffic: null
    property string period: "all"
    readonly property bool showTrafficComparison: period !== "all" && traffic?.rx != null
    property string detail: ""
    property string iconName: "wifi"
    property bool wrapSubtitle: false
    property bool actionable: false
    property bool checkable: false
    property bool selected: false
    signal clicked()
    implicitHeight: Math.max(icon.implicitHeight, labels.implicitHeight, amounts.implicitHeight) + Theme.spacingS * 2
    height: implicitHeight
    Accessible.ignored: actionable
    Accessible.role: Accessible.StaticText
    Accessible.name: [label, subtitle, value, detail].filter(Boolean).join(", ")

    Rectangle {
        anchors.fill: parent
        visible: !root.actionable
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    }
    DListItem {
        id: action
        objectName: "networkRowAction"
        // DListItem defaults to z: 1 for list views; here it is the row's
        // background and hit target, below the sibling icon and text.
        z: 0
        anchors.fill: parent
        visible: root.actionable
        isSelected: root.selected
        tooltipText: title.truncated ? root.label : ""
        Accessible.role: root.checkable ? Accessible.CheckBox : Accessible.Button
        Accessible.name: [root.label, root.subtitle, root.value].filter(Boolean).join(", ")
        Accessible.checkable: root.checkable
        Accessible.checked: root.selected
        onClicked: root.clicked()
    }
    DIcon {
        id: icon
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        name: root.checkable ? (root.selected ? "check_box" : "check_box_outline_blank") : root.iconName
        color: root.actionable ? action.contentColor : Theme.surfaceText
        size: Theme.iconSizeMedium
    }
    Column {
        id: labels
        objectName: "networkRowLabels"
        anchors.left: icon.right
        anchors.leftMargin: Theme.spacingS
        anchors.right: amounts.left
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingXS
        StyledText {
            id: title
            width: parent.width
            text: root.label
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignLeft
            color: root.actionable ? action.contentColor : Theme.surfaceText
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            visible: root.subtitle !== ""
            text: root.subtitle
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignLeft
            color: root.actionable ? action.supportingContentColor : Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: root.wrapSubtitle ? Text.WordWrap : Text.NoWrap
            elide: Text.ElideRight
        }
    }
    Column {
        id: amounts
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Math.max(root.value ? valueText.implicitWidth : 0,
                                 root.detail ? detailText.implicitWidth : 0,
                                 root.showTrafficComparison ? Math.max(downBadge.singleLineWidth, upBadge.singleLineWidth) : 0), parent.width * 0.5)
        spacing: Theme.spacingXS
        StyledText {
            id: valueText
            width: parent.width
            visible: root.value !== "" && !root.showTrafficComparison
            text: root.value
            color: root.actionable ? action.contentColor : Theme.surfaceText
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            visible: root.showTrafficComparison
            text: "↓ " + Format.bytes(root.traffic?.rx)
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Theme.fontSizeSmall
        }
        DeltaBadge {
            id: downBadge
            anchors.right: parent.right
            width: Math.min(singleLineWidth, parent.width)
            visible: root.showTrafficComparison
            delta: root.traffic?.delta_rx ?? null
            changeText: Format.change(delta)
            period: root.period
            missingComparisonText: I18n.trFor("wellbeingInsights", "No baseline")
            increaseColor: Theme.primary
            decreaseColor: Theme.primary
        }
        StyledText {
            width: parent.width
            visible: root.showTrafficComparison
            text: "↑ " + Format.bytes(root.traffic?.tx)
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Theme.fontSizeSmall
        }
        DeltaBadge {
            id: upBadge
            anchors.right: parent.right
            width: Math.min(singleLineWidth, parent.width)
            visible: root.showTrafficComparison
            delta: root.traffic?.delta_tx ?? null
            changeText: Format.change(delta)
            period: root.period
            missingComparisonText: I18n.trFor("wellbeingInsights", "No baseline")
            increaseColor: Theme.primary
            decreaseColor: Theme.primary
        }
        StyledText {
            id: detailText
            width: parent.width
            visible: root.detail !== ""
            text: root.detail
            color: root.actionable ? action.supportingContentColor : Theme.surfaceVariantText
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }
    }
}
