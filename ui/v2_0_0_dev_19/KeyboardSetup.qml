// Native settings rows for device tracking, the collector installer and refresh performance.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var controller: null
    property bool showWellbeingLink: false
    property bool feedbackError: false
    property string feedback: ""
    readonly property int intervalSeconds: controller?.keyboardInterval ?? 60
    readonly property bool tracking: controller?.keyboardTracking ?? false
    readonly property bool validInterval: /^\d+$/.test(intervalField.text)
        && Number(intervalField.text) >= 1 && Number(intervalField.text) <= 3600
    readonly property bool intervalChanged: !validInterval || Number(intervalField.text) !== intervalSeconds
    readonly property bool setupBusy: build.running || install.running
    readonly property string trackingStatus: !tracking ? tr("Tracking paused")
        : updateRequired ? tr("Collector update required") : tr(labels[state] ?? "Not connected")
    onIntervalSecondsChanged: intervalField.text = String(intervalSeconds)
    signal wellbeingSettingsRequested()
    readonly property string state: controller?.keyboardState ?? "unavailable"
    readonly property bool updateRequired: ["incompatible", "update_required"].includes(controller?.pointingState)
        || state === "incompatible"
    readonly property var labels: ({
        tracking: "Connected", connecting: "Connecting…", no_keyboard: "No keyboard connected",
        setup_required: "Setup required", permission_denied: "Access denied",
        disabled: "Tracking paused", suspended: "Tracking suspended",
        incompatible: "Collector update required. Run setup again.", session_unavailable: "Session unavailable",
        archive_error: "Archive error", unavailable: "Not connected"
    })
    readonly property string collectorPath: decodeURIComponent(Qt.resolvedUrl("../../collector/").toString().replace(/^file:\/\//, ""))
    spacing: Theme.spacingM

    function tr(label) { return I18n.trFor("wellbeingInsights", label); }
    function saveInterval() {
        if (!controller || !validInterval || !intervalChanged) return;
        controller.setKeyboardInterval(Number(intervalField.text));
    }

    component SettingsCard: Rectangle {
        default property alias fields: body.data
        width: parent.width
        height: body.implicitHeight + Theme.spacingS * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, 0.18)
        Column {
            id: body
            x: Theme.spacingM
            y: Theme.spacingS
            width: Math.max(0, parent.width - x * 2)
            spacing: Theme.spacingS
        }
    }
    component SectionLabel: StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        font.weight: Theme.fontWeightMedium
        Accessible.role: Accessible.Heading
    }
    component SettingsRow: Item {
        id: row
        required property string title
        required property string iconName
        property string subtitle: ""
        property color subtitleColor: Theme.withAlpha(Theme.surfaceText, 0.62)
        property string endIcon: ""
        property bool actionable: false
        property alias accessory: rightSide.data
        signal activated()
        implicitHeight: Math.max(56, details.implicitHeight + Theme.spacingS * 2)
        height: implicitHeight

        DListItem {
            anchors.fill: parent
            z: 0
            visible: row.actionable
            Accessible.role: Accessible.Button
            Accessible.name: row.title
            Accessible.description: row.subtitle
            onClicked: row.activated()
        }
        RowLayout {
            id: details
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingM
            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Math.min(10, Theme.cornerRadius)
                color: Theme.withAlpha(Theme.surfaceText, 0.09)
                DIcon { anchors.centerIn: parent; name: row.iconName; size: Theme.iconSizeMedium; color: Theme.surfaceText }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 3
                StyledText {
                    Layout.fillWidth: true
                    text: row.title
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.Wrap
                }
                StyledText {
                    objectName: row.objectName === "activityTrackingRow" ? "keyboardConnectionStatus" : ""
                    Layout.fillWidth: true
                    visible: row.subtitle !== ""
                    text: row.subtitle
                    color: row.subtitleColor
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                }
            }
            RowLayout { id: rightSide; visible: children.length > 0 }
            DIcon {
                visible: row.endIcon !== ""
                name: row.endIcon
                size: Theme.iconSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
            }
        }
    }

    SectionLabel { text: root.tr("Device tracking") }
    SettingsCard {
        objectName: "trackingDeviceCard"
        SettingsRow {
            objectName: "activityTrackingRow"
            width: parent.width
            title: root.tr("Activity tracking")
            subtitle: root.trackingStatus
            subtitleColor: root.tracking && (root.updateRequired || ["permission_denied", "archive_error"].includes(root.state))
                ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.62)
            iconName: "monitoring"
            accessory: DToggle {
                objectName: "deviceTrackingToggle"
                checked: root.tracking
                enabled: !!root.controller
                Accessible.name: root.tr("Device activity tracking")
                Accessible.description: root.trackingStatus
                onToggled: value => root.controller?.setKeyboardTracking(value)
            }
        }
        Rectangle {
            width: parent.width
            height: Theme.outlineWidth
            color: Theme.withAlpha(Theme.outline, 0.26)
        }
        SettingsRow {
            objectName: "keyboardSetupButton"
            width: parent.width
            title: root.tr("Collector")
            subtitle: root.setupBusy ? root.tr("Setting up…")
                : root.updateRequired ? root.tr("Update collector") : root.tr("Set up collector")
            iconName: "memory"
            endIcon: I18n.isRtl ? "chevron_left" : "chevron_right"
            actionable: true
            enabled: !root.setupBusy
            onActivated: { root.feedback = ""; root.feedbackError = false; build.running = true; }
        }
        StyledText {
            visible: text !== ""
            width: parent.width
            wrapMode: Text.Wrap
            text: root.feedback
            font.pixelSize: Theme.fontSizeSmall
            color: root.feedbackError ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.62)
        }
    }

    SectionLabel { text: root.tr("Performance") }
    SettingsCard {
        objectName: "trackingPerformanceCard"
        GridLayout {
            id: intervalGrid
            width: parent.width
            columns: width >= 345 ? 2 : 1
            columnSpacing: Theme.spacingM
            rowSpacing: Theme.spacingXS
            SettingsRow {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                title: root.tr("Refresh interval")
                subtitle: root.tr("Statistics refresh frequency")
                iconName: "sync"
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                spacing: Theme.spacingS
                DTextField {
                    id: intervalField
                    objectName: "keyboardRefreshInterval"
                    Layout.preferredWidth: 88
                    Layout.minimumWidth: 68
                    controlHeight: Theme.buttonHeightXS
                    cornerRadius: Math.min(8, Theme.cornerRadius)
                    text: String(root.intervalSeconds)
                    validator: IntValidator { bottom: 1; top: 3600 }
                    Accessible.name: root.tr("Refresh interval in seconds")
                    onAccepted: root.saveInterval()
                }
                StyledText {
                    text: root.tr("sec")
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
        DButton {
            objectName: "trackingSaveInterval"
            anchors.right: parent.right
            visible: !!root.controller && root.intervalChanged
            enabled: visible && root.validInterval
            buttonHeight: Theme.buttonHeightXS
            maximumWidth: parent.width
            variant: "filled"
            text: root.tr("Save")
            onClicked: root.saveInterval()
        }
        StyledText {
            objectName: "trackingIntervalError"
            width: parent.width
            visible: root.intervalChanged && !root.validInterval
            text: root.tr("Enter 1 to 3600 seconds.")
            color: Theme.error
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }

    SectionLabel { visible: root.showWellbeingLink; text: root.tr("Wellbeing") }
    SettingsCard {
        objectName: "trackingWellbeingCard"
        visible: root.showWellbeingLink
        SettingsRow {
            objectName: "trackingWellbeingLink"
            width: parent.width
            title: root.tr("Screen time & app limits")
            subtitle: root.tr("DMS Wellbeing settings")
            iconName: "timer"
            endIcon: "open_in_new"
            actionable: true
            onActivated: root.wellbeingSettingsRequested()
        }
    }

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
