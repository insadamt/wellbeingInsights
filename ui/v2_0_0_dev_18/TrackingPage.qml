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
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.Wrap
        }

        KeyboardSetup {
            width: parent.width
            controller: root.controller
            trackingActions: [DButton {
                readonly property bool tracking: root.controller?.keyboardTracking ?? false
                maximumWidth: parent.width
                wrapText: true
                variant: "tonal"
                buttonHeight: Theme.buttonHeightXS
                text: I18n.trFor("wellbeingInsights", tracking ? "Pause tracking" : "Enable tracking")
                iconName: tracking ? "pause" : "play_arrow"
                enabled: !!root.controller
                onClicked: root.controller.setKeyboardTracking(!tracking)
            }]
        }

        ArchiveSection {
            compact: true
            width: parent.width
            title: I18n.trFor("wellbeingInsights", "Screen time & app limits")
            DButton {
                maximumWidth: parent.width
                wrapText: true
                variant: "text"
                buttonHeight: Theme.buttonHeightXS
                text: I18n.trFor("wellbeingInsights", "Open DMS Wellbeing settings")
                iconName: "open_in_new"
                onClicked: root.wellbeingSettingsRequested()
            }
        }
    }
}
