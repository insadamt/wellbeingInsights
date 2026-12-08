// Displays the native DMS setup action and the screen collector's provider load state.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    required property string state
    required property var controller
    readonly property bool busy: controller?.screenProviderBusy ?? false
    readonly property var error: controller?.screenProviderError ?? null
    readonly property bool canEnable: ["awaiting_provider", "unavailable"].includes(state)
    height: canEnable ? implicitHeight : 0
    visible: canEnable
    spacing: Theme.spacingS

    DButton {
        objectName: "digitalActivityScreenProvider"
        text: root.busy ? I18n.trFor("wellbeingInsights", "Enabling screen provider…")
                            : I18n.trFor("wellbeingInsights", "Enable screen provider")
        iconName: "display_settings"
        enabled: !root.busy && !!root.controller
        onClicked: root.controller.enableScreenProvider()
    }
    StyledText {
        visible: root.error !== null
        text: I18n.trFor("wellbeingInsights", "Could not enable the screen provider")
            + (root.error ? "\n" + root.error : "")
        textFormat: Text.PlainText
        color: Theme.error
        width: parent.width
        wrapMode: Text.Wrap
    }
}
