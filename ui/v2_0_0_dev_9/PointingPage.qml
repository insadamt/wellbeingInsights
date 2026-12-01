// Presents the saved pointing catalog and live connection status using native DMS device controls.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DFlickable {
    id: root
    objectName: "digitalActivityPointing"
    property var controller: null
    property bool live: false
    property int requestSerial: 0
    property string token: ""
    property var devices: []
    property bool catalogReady: false
    readonly property string state: controller?.pointingState ?? "unavailable"
    readonly property var messages: ({
        connecting: "Connecting to device collector…",
        setup_required: "Device collector setup required",
        permission_denied: "Device collector access denied",
        incompatible: "Device collector needs an update",
        disabled: "Device tracking paused",
        suspended: "Device detection suspended",
        session_unavailable: "Device detection requires a local graphical session",
        unavailable: "Device collector unavailable"
    })

    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true

    function refresh() {
        if (!live || !controller) return;
        token = "pointing:" + Date.now() + ":" + (++requestSerial);
        controller.requestOperation({operation: "pointing_catalog", request_token: token}, "pointingCatalog");
    }

    function handleEscape() { return management.handleEscape(); }

    onLiveChanged: if (live) refresh()
    onControllerChanged: refresh()

    Connections {
        target: root.controller
        function onPointingCatalogChanged() { root.refresh(); }
        function onArchiveChanged() { if (!root.controller?.results.pointingCatalog) root.refresh(); }
        function onResultsChanged() {
            const result = root.controller?.results.pointingCatalog;
            if (root.live && result?.request_token === root.token) {
                root.devices = result.devices;
                root.catalogReady = true;
            }
        }
        function onActionCompleted(operation, result, key) {
            if (key !== management.pending) return;
            management.pending = "";
            management.reset();
            root.refresh();
        }
        function onActionFailed(operation, message, key) {
            if (key !== management.pending) return;
            management.pending = "";
            management.error = message;
        }
    }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingM

        StyledText {
            text: I18n.trFor("wellbeingInsights", "Pointing Devices")
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Theme.fontWeightMedium
        }
        StyledText {
            visible: root.state !== "ready" || (root.catalogReady && root.devices.length === 0)
            width: parent.width
            text: root.state === "ready" ? I18n.trFor("wellbeingInsights", "No pointing devices detected")
                : I18n.trFor("wellbeingInsights", root.messages[root.state] ?? root.messages.unavailable)
            color: Theme.surfaceVariantText
            wrapMode: Text.WordWrap
        }
        DButton {
            visible: ["setup_required", "permission_denied", "incompatible", "unavailable", "disabled"].includes(root.state)
            enabled: !!root.controller
            iconName: root.state === "disabled" ? "play_arrow" : "refresh"
            text: root.state === "disabled" ? I18n.trFor("wellbeingInsights", "Enable device tracking")
                : I18n.trFor("wellbeingInsights", "Retry")
            onClicked: {
                if (root.state === "disabled") root.controller.setKeyboardTracking(true);
                else root.controller.retryKeyboard();
            }
        }
        DeviceManagement {
            id: management
            width: parent.width
            pointing: true
            devices: root.devices
            connected: root.controller?.pointingConnected ?? null
            onSubmitted: request => {
                error = "";
                pending = root.controller.runAction(request.operation, "", true, request);
            }
        }
    }
}
