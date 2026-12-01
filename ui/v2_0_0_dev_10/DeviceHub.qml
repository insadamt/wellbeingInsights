// Manages user-confirmed devices, connection assignments, and live timing through the shared archive queue.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DFlickable {
    id: root
    property var controller: null
    property bool live: false
    property bool pointingOnly: false
    property bool showBack: false
    signal backRequested()
    signal collectorSetupRequested()
    readonly property string collectorState: controller?.keyboardState ?? "unavailable"
    readonly property var collectorMessages: ({
        incompatible: "Device collector update required",
        setup_required: "Device collector setup required",
        permission_denied: "Device collector access denied",
        unavailable: "Device collector unavailable",
        disabled: "Device tracking paused",
        suspended: "Device detection suspended",
        session_unavailable: "Device detection requires a local graphical session",
        archive_error: "Device observations could not be saved"
    })
    property var catalog: ({devices: [], connections: []})
    property string token: ""
    property int serial: 0
    property string pending: ""
    property string error: ""
    property string editorMode: ""
    property var editing: null
    property var mergeMembers: []
    property string mergeName: ""
    objectName: "digitalActivityDeviceHub"
    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true

    function refresh() {
        if (!live || !controller) return;
        token = "devices:" + Date.now() + ":" + (++serial);
        controller.requestOperation({operation: "device_catalog", request_token: token}, pointingOnly ? "pointingDevices" : "allDevices");
    }
    function submit(request) {
        error = "";
        pending = controller.runAction(request.operation, "", true, request);
    }
    function handleEscape() {
        if (pending) return true;
        if (editorMode) { editorMode = ""; return true; }
        if (mergeMembers.length) { mergeMembers = []; return true; }
        return false;
    }
    function begin(mode, device) {
        editing = device || null;
        editorMode = mode;
    }
    onLiveChanged: if (live) refresh()
    onControllerChanged: refresh()
    Connections {
        target: root.controller
        function onDevicesChanged() { root.refresh(); }
        function onDeviceSessionChanged() { root.refresh(); }
        function onArchiveChanged() { root.refresh(); }
        function onResultsChanged() {
            const result = root.controller?.results[root.pointingOnly ? "pointingDevices" : "allDevices"];
            if (result?.request_token === root.token) root.catalog = result;
        }
        function onActionCompleted(operation, result, key) {
            if (key !== root.pending) return;
            root.pending = "";
            root.editorMode = "";
            root.mergeMembers = [];
            root.refresh();
        }
        function onActionFailed(operation, message, key) {
            if (key !== root.pending) return;
            root.pending = "";
            root.error = message;
        }
    }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingM
        DButton {
            visible: root.showBack && !root.editorMode
            text: I18n.trFor("wellbeingInsights", "Back to keyboard statistics")
            iconName: "arrow_back"
            onClicked: root.backRequested()
        }
        StyledText {
            text: root.pointingOnly ? I18n.trFor("wellbeingInsights", "Pointing Devices") : I18n.trFor("wellbeingInsights", "Devices")
            font.pixelSize: Theme.fontSizeLarge
        }
        StyledText {
            width: parent.width
            visible: root.error !== ""
            text: root.error
            color: Theme.error
            wrapMode: Text.WordWrap
        }
        StyledText {
            width: parent.width
            visible: !!root.collectorMessages[root.collectorState]
            text: I18n.trFor("wellbeingInsights", root.collectorMessages[root.collectorState] ?? "")
            wrapMode: Text.WordWrap
            color: Theme.surfaceVariantText
        }
        DButton {
            visible: ["incompatible", "setup_required", "permission_denied", "unavailable", "disabled"].includes(root.collectorState)
            text: I18n.trFor("wellbeingInsights", "Collector settings")
            iconName: "settings"
            onClicked: root.collectorSetupRequested()
        }
        Column {
            width: parent.width
            visible: !root.editorMode
            spacing: Theme.spacingS
            DButton {
                text: I18n.trFor("wellbeingInsights", "Add device")
                iconName: "add"
                enabled: !root.pending
                onClicked: root.begin("add", null)
            }
            StyledText {
                visible: !root.catalog.devices.length
                text: I18n.trFor("wellbeingInsights", "No devices added")
            }
            Repeater {
                model: root.catalog.devices.filter(device => !root.pointingOnly || device.kind !== "keyboard")
                DCard {
                    id: deviceCard
                    required property var modelData
                    property bool expanded: false
                    width: parent.width
                    implicitHeight: deviceBody.implicitHeight + pad * 2
                    Column {
                        id: deviceBody
                        width: parent.width
                        spacing: Theme.spacingS
                        StyledText {
                            width: parent.width
                            text: deviceCard.modelData.name
                            elide: Text.ElideRight
                        }
                        StyledText {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: deviceCard.modelData.kind + " · " + I18n.trFor("wellbeingInsights",
                                ({connected: "Connected", disconnected: "Disconnected", unavailable: "Status unavailable"})[deviceCard.modelData.status])
                        }
                        Flow {
                            width: parent.width
                            spacing: Theme.spacingS
                            DButton { text: I18n.trFor("wellbeingInsights", "Edit"); enabled: !root.pending; onClicked: root.begin("edit", deviceCard.modelData) }
                            DButton {
                                text: I18n.trFor("wellbeingInsights", "Connections")
                                variant: "text"
                                onClicked: deviceCard.expanded = !deviceCard.expanded
                            }
                            DButton {
                                text: I18n.trFor("wellbeingInsights", "Merge")
                                enabled: !root.pending
                                iconName: root.mergeMembers.includes(deviceCard.modelData.id) ? "check_box" : "check_box_outline_blank"
                                onClicked: {
                                    if (root.mergeMembers.length === 0) root.mergeName = deviceCard.modelData.name;
                                    root.mergeMembers = root.mergeMembers.includes(deviceCard.modelData.id)
                                        ? root.mergeMembers.filter(id => id !== deviceCard.modelData.id) : [...root.mergeMembers, deviceCard.modelData.id];
                                }
                            }
                            DButton {
                                text: I18n.trFor("wellbeingInsights", "Separate")
                                visible: deviceCard.modelData.connections.length > 0
                                enabled: !root.pending
                                onClicked: root.begin("separate", deviceCard.modelData)
                            }
                        }
                        Column {
                            width: parent.width
                            visible: deviceCard.expanded
                            spacing: Theme.spacingS
                            Repeater {
                                model: deviceCard.modelData.connections
                                DeviceConnection { required property var modelData; connection: modelData }
                            }
                        }
                    }
                }
            }
            DTextField {
                visible: root.mergeMembers.length > 0
                width: parent.width
                labelText: I18n.trFor("wellbeingInsights", "Device name")
                maximumLength: 120
                text: root.mergeName
                onTextEdited: root.mergeName = text
            }
            DButton {
                visible: root.mergeMembers.length > 0
                text: I18n.trFor("wellbeingInsights", "Merge selected devices")
                enabled: !root.pending && root.mergeMembers.length >= 2 && root.mergeName.trim() !== ""
                onClicked: root.submit({operation: "device_merge", name: root.mergeName, members: root.mergeMembers})
            }
        }
        Loader {
            width: parent.width
            active: root.editorMode !== ""
            sourceComponent: DeviceEditor {
                width: parent.width
                catalog: root.catalog
                mode: root.editorMode
                editing: root.editing
                busy: root.pending !== ""
                onSubmitted: request => root.submit(request)
                onCancelled: root.editorMode = ""
            }
        }
    }
}
