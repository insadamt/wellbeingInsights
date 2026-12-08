// Tracking & limits settings use the shared collector controls and DMS Wellbeing settings link.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

ActivityFormScroll {
    id: root
    objectName: "digitalActivityTrackingPage"
    property var controller: null
    signal wellbeingSettingsRequested()
    contentHeight: content.implicitHeight + Theme.spacingM

    Column {
        id: content
        width: Math.min(parent.width, Theme.fontSizeMedium * 62)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingM

        StyledText {
            width: parent.width
            text: I18n.trFor("wellbeingInsights", "Tracking & limits")
            font.pixelSize: Theme.fontSizeLarge + 3
            font.weight: Theme.fontWeightMedium
            Accessible.role: Accessible.Heading
            wrapMode: Text.Wrap
        }

        KeyboardSetup {
            width: parent.width
            controller: root.controller
            showWellbeingLink: true
            onWellbeingSettingsRequested: root.wellbeingSettingsRequested()
        }
    }
}
