// Centered switch for the three primary areas; keeps Settings separate at the edge.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root
    property string area: "wellbeing"
    signal areaRequested(string area)
    implicitHeight: Math.max(tabs.height, settings.height)
    readonly property real segmentHeight: Theme.buttonHeightXS
    readonly property real labelWidth: Math.ceil(Math.max(wellbeingLabel.implicitWidth, devicesLabel.implicitWidth, networkLabel.implicitWidth))
    readonly property real segmentPadding: Theme.spacingS + 2
    readonly property real segmentIconSize: Theme.iconSizeSmall
    readonly property real idealWidth: 3 * (labelWidth + segmentIconSize + Theme.spacingXS + 2 * segmentPadding) + 4 * Theme.spacingXS
    readonly property real edgeReserve: settings.width + Theme.spacingM

    StyledText {
        id: wellbeingLabel
        visible: false
        text: I18n.trFor("wellbeingInsights", "Wellbeing")
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
    }
    StyledText {
        id: devicesLabel
        visible: false
        text: I18n.trFor("wellbeingInsights", "Devices")
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
    }

    StyledText {
        id: networkLabel
        visible: false
        text: I18n.trFor("wellbeingInsights", "Network")
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
    }

    Rectangle {
        id: tabs
        objectName: "digitalActivityPrimaryNavigation"
        anchors.centerIn: parent
        width: Math.max(0, Math.min(root.idealWidth, root.width - 2 * root.edgeReserve))
        height: root.segmentHeight + Theme.spacingXS * 2
        radius: Math.min(Theme.cornerRadius, 10)
        color: Theme.withAlpha(Theme.surfaceText, 0.075)
        Accessible.role: Accessible.PageTabList

        Row {
            id: segments
            anchors.fill: parent
            anchors.margins: Theme.spacingXS
            spacing: Theme.spacingXS
            layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
            readonly property real segmentWidth: Math.max(0, (width - 2 * spacing) / 3)
            readonly property bool iconOnly: segmentWidth + 0.5 < root.labelWidth + root.segmentIconSize + Theme.spacingXS + 2 * root.segmentPadding

            DButton {
                id: wellbeing
                objectName: "digitalActivityWellbeingTab"
                width: segments.segmentWidth
                buttonHeight: root.segmentHeight
                iconSize: root.segmentIconSize
                horizontalPadding: root.segmentPadding
                radius: Math.max(0, tabs.radius - Theme.spacingXS)
                iconName: "digital_wellbeing"
                text: segments.iconOnly ? "" : wellbeingLabel.text
                variant: root.area === "wellbeing" ? "tonal" : "text"
                backgroundColor: root.area === "wellbeing" ? Theme.withAlpha(Theme.surfaceText, 0.14) : "transparent"
                textColor: root.area === "wellbeing" ? Theme.surfaceText : Theme.surfaceVariantText
                tooltipText: segments.iconOnly ? Accessible.name : ""
                Accessible.role: Accessible.PageTab
                Accessible.name: I18n.trFor("wellbeingInsights", "Wellbeing")
                Accessible.selected: root.area === "wellbeing"
                Keys.onRightPressed: (I18n.isRtl ? network : devices).forceActiveFocus()
                Keys.onLeftPressed: (I18n.isRtl ? devices : network).forceActiveFocus()
                onClicked: root.areaRequested("wellbeing")
            }
            DButton {
                id: devices
                objectName: "digitalActivityDevicesTab"
                width: segments.segmentWidth
                buttonHeight: root.segmentHeight
                iconSize: root.segmentIconSize
                horizontalPadding: root.segmentPadding
                radius: Math.max(0, tabs.radius - Theme.spacingXS)
                iconName: "devices"
                text: segments.iconOnly ? "" : devicesLabel.text
                variant: root.area === "devices" ? "tonal" : "text"
                backgroundColor: root.area === "devices" ? Theme.withAlpha(Theme.surfaceText, 0.14) : "transparent"
                textColor: root.area === "devices" ? Theme.surfaceText : Theme.surfaceVariantText
                tooltipText: segments.iconOnly ? Accessible.name : ""
                Accessible.role: Accessible.PageTab
                Accessible.name: I18n.trFor("wellbeingInsights", "Devices")
                Accessible.selected: root.area === "devices"
                Keys.onRightPressed: (I18n.isRtl ? wellbeing : network).forceActiveFocus()
                Keys.onLeftPressed: (I18n.isRtl ? network : wellbeing).forceActiveFocus()
                onClicked: root.areaRequested("devices")
            }
            DButton {
                id: network
                objectName: "digitalActivityNetworkTab"
                width: segments.segmentWidth
                buttonHeight: root.segmentHeight
                iconSize: root.segmentIconSize
                horizontalPadding: root.segmentPadding
                radius: Math.max(0, tabs.radius - Theme.spacingXS)
                iconName: "wifi"
                text: segments.iconOnly ? "" : networkLabel.text
                variant: root.area === "network" ? "tonal" : "text"
                backgroundColor: root.area === "network" ? Theme.withAlpha(Theme.surfaceText, 0.14) : "transparent"
                textColor: root.area === "network" ? Theme.surfaceText : Theme.surfaceVariantText
                tooltipText: segments.iconOnly ? Accessible.name : ""
                Accessible.role: Accessible.PageTab
                Accessible.name: networkLabel.text
                Accessible.selected: root.area === "network"
                Keys.onRightPressed: (I18n.isRtl ? devices : wellbeing).forceActiveFocus()
                Keys.onLeftPressed: (I18n.isRtl ? wellbeing : devices).forceActiveFocus()
                onClicked: root.areaRequested("network")
            }
        }
    }

    DActionButton {
        id: settings
        objectName: "digitalActivitySettingsGear"
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        iconName: "settings"
        iconFilled: root.area === "settings"
        backgroundColor: root.area === "settings" ? Theme.secondaryContainer : "transparent"
        tooltipText: I18n.trFor("wellbeingInsights", "Settings")
        Accessible.name: tooltipText
        Accessible.selected: root.area === "settings"
        onClicked: root.areaRequested("settings")
    }
}
