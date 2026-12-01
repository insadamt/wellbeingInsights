// Hosts the shared device collector opt-out and the existing DMS Wellbeing settings entry.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var controller: null
    signal wellbeingSettingsRequested()
    spacing: Theme.spacingM

    StyledText {
        text: I18n.trFor("wellbeingInsights", "Tracking & limits")
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
    }
    DButton {
        text: I18n.trFor("wellbeingInsights", "DMS Wellbeing settings")
        iconName: "open_in_new"
        onClicked: root.wellbeingSettingsRequested()
    }
    KeyboardSetup { width: parent.width; controller: root.controller }
    DButton {
        readonly property bool tracking: root.controller?.keyboardTracking ?? false
        text: tracking ? I18n.trFor("wellbeingInsights", "Pause device tracking")
                       : I18n.trFor("wellbeingInsights", "Enable device tracking")
        iconName: tracking ? "pause" : "play_arrow"
        enabled: !!root.controller
        onClicked: root.controller.setKeyboardTracking(!tracking)
    }
}
