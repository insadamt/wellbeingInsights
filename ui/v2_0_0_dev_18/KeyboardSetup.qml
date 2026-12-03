// Collector setup and refresh settings for the app and DMS plugin panel. Uses the existing controller and installer.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var controller: null
    property bool feedbackError: false
    property string feedback: ""
    property bool intervalSaved: false
    readonly property bool validInterval: /^\d+$/.test(intervalField.text)
        && Number(intervalField.text) >= 1 && Number(intervalField.text) <= 3600
    readonly property string state: controller?.keyboardState ?? "unavailable"
    readonly property bool updateRequired: ["incompatible", "update_required"].includes(controller?.pointingState)
        || state === "incompatible"
    property alias trackingActions: extraActions.data
    readonly property var labels: ({
        tracking: "Connected", connecting: "Connecting…", no_keyboard: "No keyboard connected",
        setup_required: "Setup required", permission_denied: "Access denied",
        disabled: "Tracking paused", suspended: "Tracking suspended",
        incompatible: "Collector update required. Run setup again.", session_unavailable: "Session unavailable",
        archive_error: "Archive error", unavailable: "Not connected"
    })
    readonly property string collectorPath: decodeURIComponent(Qt.resolvedUrl("../../collector/").toString().replace(/^file:\/\//, ""))
    spacing: Theme.spacingS

    ArchiveSection {
        compact: true
        width: parent.width
        title: I18n.trFor("wellbeingInsights", "Device tracking")
        StyledText {
            objectName: "keyboardConnectionStatus"
            width: parent.width
            text: root.updateRequired ? I18n.trFor("wellbeingInsights", "Collector update required")
                : I18n.trFor("wellbeingInsights", root.labels[root.state] ?? "Not connected")
            color: root.updateRequired || ["permission_denied", "archive_error"].includes(root.state) ? Theme.error : Theme.surfaceVariantText
            wrapMode: Text.Wrap
        }
        DButton {
            objectName: "keyboardSetupButton"
            maximumWidth: parent.width
            wrapText: true
            buttonHeight: Theme.buttonHeightXS
            variant: root.updateRequired || root.state === "setup_required" ? "filled" : "tonal"
            text: build.running || install.running ? I18n.trFor("wellbeingInsights", "Setting up…")
                : root.updateRequired ? I18n.trFor("wellbeingInsights", "Update collector")
                : I18n.trFor("wellbeingInsights", "Set up collector")
            iconName: "keyboard"
            enabled: !build.running && !install.running
            onClicked: { root.feedback = ""; root.feedbackError = false; build.running = true; }
        }
        Flow { id: extraActions; width: parent.width; spacing: Theme.spacingS; visible: children.length > 0 }
        StyledText {
            visible: root.feedback !== ""
            width: parent.width
            wrapMode: Text.Wrap
            text: root.feedback
            font.pixelSize: Theme.fontSizeSmall
            color: root.feedbackError ? Theme.error : Theme.surfaceVariantText
        }
    }

    ArchiveSection {
        compact: true
        width: parent.width
        title: I18n.trFor("wellbeingInsights", "Refresh interval")
        Flow {
            id: refreshRow
            width: parent.width
            spacing: Theme.spacingS
            readonly property bool inline: width >= Theme.fontSizeMedium * 19 + saveInterval.width
            DTextField {
                id: intervalField
                objectName: "keyboardRefreshInterval"
                width: refreshRow.inline ? Math.min(Theme.fontSizeMedium * 21, refreshRow.width - saveInterval.width - refreshRow.spacing) : refreshRow.width
                labelText: I18n.trFor("wellbeingInsights", "Seconds")
                controlHeight: Theme.buttonHeightXS
                cornerRadius: Math.min(8, Theme.cornerRadius)
                text: String(root.controller?.keyboardInterval ?? 60)
                validator: IntValidator { bottom: 1; top: 3600 }
                onTextEdited: root.intervalSaved = false
                onAccepted: if (saveInterval.enabled) saveInterval.clicked()
            }
            DButton {
                id: saveInterval
                maximumWidth: refreshRow.width
                buttonHeight: Theme.buttonHeightXS
                variant: "tonal"
                iconName: root.intervalSaved ? "check" : ""
                text: root.intervalSaved ? I18n.trFor("wellbeingInsights", "Saved") : I18n.trFor("wellbeingInsights", "Save")
                enabled: !!root.controller && root.validInterval && Number(intervalField.text) !== root.controller.keyboardInterval
                onClicked: {
                    root.controller.setKeyboardInterval(Number(intervalField.text));
                    root.intervalSaved = true;
                    savedTimer.restart();
                }
            }
        }
        StyledText {
            width: parent.width
            visible: intervalField.text !== "" && !root.validInterval
            text: I18n.trFor("wellbeingInsights", "Enter 1 to 3600 seconds.")
            color: Theme.error
            wrapMode: Text.Wrap
        }
    }

    Timer { id: savedTimer; interval: 2200; onTriggered: root.intervalSaved = false }

    Process {
        id: build
        command: ["cargo", "build", "--release", "--locked", "--manifest-path", root.collectorPath + "Cargo.toml"]
        stderr: StdioCollector {}
        onExited: (code, status) => {
            if (code !== 0) {
                root.feedbackError = true;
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
                root.feedbackError = true;
                root.feedback = I18n.trFor("wellbeingInsights", "Setup failed or authentication was cancelled.");
                return;
            }
            root.feedback = I18n.trFor("wellbeingInsights", "Setup complete. Sign out and back in if access was newly granted.");
            root.controller?.retryKeyboard();
        }
    }
}
