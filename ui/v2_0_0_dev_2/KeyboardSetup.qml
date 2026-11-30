// Keyboard setup and connection status for the DMS settings surfaces.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var controller: null
    property string feedback: ""
    readonly property string state: controller?.keyboardState ?? "unavailable"
    readonly property var labels: ({
        tracking: "Connected", connecting: "Connecting…", no_keyboard: "No keyboard connected",
        setup_required: "Setup required", permission_denied: "Access denied",
        disabled: "Tracking paused", suspended: "Tracking suspended",
        incompatible: "Collector update required", session_unavailable: "Session unavailable",
        archive_error: "Archive error", unavailable: "Not connected"
    })
    readonly property string collectorPath: decodeURIComponent(Qt.resolvedUrl("../../collector/").toString().replace(/^file:\/\//, ""))
    spacing: Theme.spacingS

    StyledText {
        text: I18n.trFor("wellbeingInsights", "Keyboard")
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
    }
    StyledText {
        objectName: "keyboardConnectionStatus"
        text: I18n.trFor("wellbeingInsights", root.labels[root.state] ?? "Not connected")
        color: Theme.surfaceText
    }
    DButton {
        objectName: "keyboardSetupButton"
        text: build.running || install.running ? I18n.trFor("wellbeingInsights", "Setting up…") : I18n.trFor("wellbeingInsights", "Set up keyboard tracking")
        iconName: "keyboard"
        enabled: !build.running && !install.running
        onClicked: { root.feedback = ""; build.running = true; }
    }
    StyledText {
        visible: root.feedback !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.feedback
        color: Theme.surfaceText
    }

    Process {
        id: build
        command: ["cargo", "build", "--release", "--locked", "--manifest-path", root.collectorPath + "Cargo.toml"]
        stderr: StdioCollector {}
        onExited: (code, status) => {
            if (code !== 0) {
                root.feedback = I18n.trFor("wellbeingInsights", "Build failed. Check that Rust and Cargo are installed.");
                return;
            }
            install.running = true;
        }
    }
    Process {
        id: install
        command: ["pkexec", "sh", root.collectorPath + "setup.sh", "install", Quickshell.env("USER"), root.collectorPath + "target/release/digital-activity-collector"]
        stderr: StdioCollector {}
        onExited: (code, status) => {
            if (code !== 0) {
                root.feedback = I18n.trFor("wellbeingInsights", "Setup failed or authentication was cancelled.");
                return;
            }
            root.feedback = I18n.trFor("wellbeingInsights", "Setup complete. Sign out and back in to activate access.");
            root.controller?.retryKeyboard();
        }
    }
}
