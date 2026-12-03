// Starts the optional Hyprland event provider behind an explicit native DMS action.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    required property string state
    readonly property string script: decodeURIComponent(Qt.resolvedUrl("../../collector/hyprland/enable.sh").toString().replace(/^file:\/\//, ""))
    property string error: ""
    readonly property bool canEnable: ["awaiting_provider", "unavailable"].includes(state)
    height: canEnable ? implicitHeight : 0
    visible: canEnable
    spacing: Theme.spacingS

    DButton {
        objectName: "digitalActivityScreenProvider"
        text: setup.running ? I18n.trFor("wellbeingInsights", "Enabling screen provider…")
                            : I18n.trFor("wellbeingInsights", "Enable screen provider")
        iconName: "display_settings"
        enabled: !setup.running
        onClicked: { root.error = ""; setup.running = true; }
    }
    StyledText {
        visible: root.error !== ""
        text: root.error
        textFormat: Text.PlainText
        color: Theme.error
        width: parent.width
        wrapMode: Text.Wrap
    }
    Process {
        id: setup
        command: ["/bin/sh", root.script]
        stdout: StdioCollector { id: output }
        stderr: StdioCollector { id: errors }
        onExited: (exitCode, _) => {
            if (exitCode !== 0) {
                const detail = (errors.text || output.text).trim().split("\n").slice(-1)[0];
                root.error = I18n.trFor("wellbeingInsights", "Could not enable the screen provider")
                    + (detail ? "\n" + detail : "");
            }
        }
    }
}
