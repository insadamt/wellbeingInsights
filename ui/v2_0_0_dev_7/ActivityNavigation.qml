// Provides the primary DMS destinations and an accessible Settings gear.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root
    property string area: "wellbeing"
    signal areaRequested(string area)
    implicitHeight: tabs.implicitHeight

    DNavigationBar {
        id: tabs
        objectName: "digitalActivityPrimaryNavigation"
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Math.min(implicitWidth, parent.width - settings.width - Theme.spacingM)
        currentIndex: root.area === "wellbeing" ? 0 : root.area === "devices" ? 1 : -1
        nextFocusTarget: settings
        model: [
            {icon: "digital_wellbeing", text: I18n.trFor("wellbeingInsights", "Wellbeing")},
            {icon: "devices", text: I18n.trFor("wellbeingInsights", "Devices")}
        ]
        onActivated: index => root.areaRequested(index === 0 ? "wellbeing" : "devices")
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
