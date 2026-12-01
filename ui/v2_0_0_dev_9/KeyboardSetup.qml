// Shared device collector setup and keyboard refresh interval for DMS settings.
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
    readonly property bool updateRequired: controller?.pointingState === "incompatible" || state === "incompatible"
    readonly property var labels: ({
        tracking: "Connected", connecting: "Connecting…", no_keyboard: "No keyboard connected",
        setup_required: "Setup required", permission_denied: "Access denied",
        disabled: "Tracking paused", suspended: "Tracking suspended",
        incompatible: "Collector update required. Run setup again.", session_unavailable: "Session unavailable",
        archive_error: "Archive error", unavailable: "Not connected"
    })
    readonly property string collectorPath: decodeURIComponent(Qt.resolvedUrl("../../collector/").toString().replace(/^file:\/\//, ""))
    spacing: Theme.spacingS

    StyledText {
        text: I18n.trFor("wellbeingInsights", "Device tracking")
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
    }
    StyledText {
        objectName: "keyboardConnectionStatus"
        text: root.updateRequired ? I18n.trFor("wellbeingInsights", "Collector update required")
            : I18n.trFor("wellbeingInsights", root.labels[root.state] ?? "Not connected")
        color: Theme.surfaceText
    }
    Row {
        width: parent.width
        spacing: Theme.spacingS
        DTextField {
            id: intervalField
            objectName: "keyboardRefreshInterval"
            width: Math.max(0, parent.width - saveInterval.width - parent.spacing)
            labelText: I18n.trFor("wellbeingInsights", "Refresh interval (seconds)")
            text: String(root.controller?.keyboardInterval ?? 60)
            validator: IntValidator { bottom: 1; top: 3600 }
            onAccepted: saveInterval.clicked()
        }
        DButton {
            id: saveInterval
            anchors.verticalCenter: parent.verticalCenter
            text: I18n.trFor("wellbeingInsights", "Save")
            enabled: !!root.controller && Number(intervalField.text) >= 1 && Number(intervalField.text) <= 3600 && /^\d+$/.test(intervalField.text)
            onClicked: root.controller.setKeyboardInterval(Number(intervalField.text))
        }
    }
    DButton {
        objectName: "keyboardSetupButton"
        text: build.running || install.running ? I18n.trFor("wellbeingInsights", "Setting up…") : root.updateRequired ? I18n.trFor("wellbeingInsights", "Update device collector") : I18n.trFor("wellbeingInsights", "Set up device tracking")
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
            root.feedback = I18n.trFor("wellbeingInsights", "Setup complete. Sign out and back in if access was newly granted.");
            root.controller?.retryKeyboard();
        }
    }
}
