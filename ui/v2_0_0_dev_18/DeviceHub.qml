// Manages registered devices and unregistered detections using the shared window Back action.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

ActivityFormScroll {
    id: root
    objectName: "digitalActivityDeviceHub"
    property var controller: null
    property bool live: false
    property bool externalBack: false
    signal backFocusRequested()
    signal collectorSetupRequested()
    signal activityRequested(var device)

    property string page: "list"
    property string detailId: ""
    property var draft: null
    property var mergeMembers: []
    property var catalog: ({devices: [], detections: []})
    property bool loaded: false
    property string token: ""
    property int serial: 0
    property string pending: ""
    property string error: ""
    property real browserY: 0
    property string searchQuery: ""
    property string mergeSearchQuery: ""
    readonly property var visibleDevices: catalog.devices.filter(device => Labels.matches(device, searchQuery, root.tr))
    readonly property var visibleMergeCandidates: compatible.filter(device => Labels.matches(device, mergeSearchQuery, root.tr))
    readonly property bool browsing: page === "list"
    readonly property var detailDevice: catalog.devices.find(device => device.id === detailId) ?? null
    readonly property var compatible: catalog.devices.filter(device => device.id !== detailId && device.kind === detailDevice?.kind)
    readonly property var backLabels: ({detect: "Back to devices", detail: "Back to devices", add: "Back to Add device",
        edit: "Back to device", delete: "Back to device", separate: "Back to device", merge: "Back to device"})
    readonly property string backDestination: backLabels[page] ? tr(backLabels[page]) : ""
    readonly property var headings: ({list: "Manage devices", detect: "Add device", add: "Add device",
        edit: "Edit device", delete: "Delete device", merge: "Merge devices", separate: "Separate identity"})
    readonly property string collectorState: controller?.keyboardState ?? "unavailable"
    readonly property var collectorMessages: ({incompatible: "Device collector update required", setup_required: "Device collector setup required",
        permission_denied: "Device collector access denied", unavailable: "Device collector unavailable", disabled: "Device tracking paused"})
    contentHeight: body.implicitHeight + Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    function refresh() {
        if (!live || !controller) return;
        token = "devices:" + Date.now() + ":" + (++serial);
        controller.requestOperation({operation: "device_catalog", request_token: token}, "allDevices");
    }
    function open(next) {
        if (browsing) browserY = contentY;
        page = next;
        contentY = next === "list" ? browserY : 0;
        error = "";
        Qt.callLater(() => {
            if (!root.live || root.page !== next) return;
            if (["add", "edit", "separate"].includes(next)) nameForm.item?.focusName();
            else if (next === "delete") cancelDelete.forceActiveFocus();
            else if (root.externalBack && root.backDestination) root.backFocusRequested();
            else if (root.backDestination) localBack.forceActiveFocus();
            else addButton.forceActiveFocus();
        });
    }
    function showDevice(device) {
        detailId = device.id;
        open("detail");
    }
    function handleEscape() {
        if (pending) return true;
        if (page === "list") return false;
        if (page === "add") open("detect");
        else if (["edit", "separate", "merge", "delete"].includes(page)) open("detail");
        else open("list");
        return true;
    }
    function begin(action, identity) {
        const subject = action === "add" ? identity : detailDevice;
        if (!subject) return;
        draft = {name: identity?.name ?? subject.name, hardware: identity?.id ?? "", device: subject.id,
            membership: subject.membership ?? "", kind: subject.kind};
        mergeMembers = action === "merge" ? [{id: subject.id, membership: subject.membership}] : [];
        if (action === "merge") mergeSearchQuery = "";
        open(action);
    }
    function toggleMerge(device) {
        const selected = mergeMembers.some(member => member.id === device.id);
        mergeMembers = selected ? mergeMembers.filter(member => member.id !== device.id)
            : [...mergeMembers, {id: device.id, membership: device.membership}];
    }
    function submit(label, kind) {
        if (pending) return;
        const action = "device_" + (page === "edit" ? "update" : page);
        const request = page === "merge" ? {name: label, members: mergeMembers} : Object.assign({}, draft, {name: label, kind: kind});
        error = "";
        pending = controller.runAction(action, "", true, request);
    }

    onLiveChanged: if (live) refresh()
    onControllerChanged: refresh()
    Connections {
        target: root.controller
        function onDevicesChanged() { root.refresh(); }
        function onDeviceSessionChanged() { root.refresh(); }
        function onArchiveChanged() { root.refresh(); }
        function onResultsChanged() {
            const result = root.controller?.results.allDevices;
            if (!root.live || result?.request_token !== root.token) return;
            root.catalog = result;
            root.loaded = true;
            if (["detail", "edit", "separate", "merge", "delete"].includes(root.page) && !root.detailDevice && !root.pending)
                root.open("list");
        }
        function onActionCompleted(operation, result, key) {
            if (key !== root.pending) return;
            root.pending = "";
            root.detailId = result.selection;
            root.open(["device_add", "device_delete"].includes(operation) ? "list" : "detail");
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
        width: Math.min(root.width, Theme.fontSizeMedium * 59)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingM

        ActivityBackButton {
            id: localBack
            visible: !root.externalBack && root.backDestination !== ""
            enabled: !root.pending
            destinationLabel: root.backDestination
            onClicked: root.handleEscape()
        }
        Flow {
            id: header
            width: parent.width
            visible: root.page !== "detail"
            spacing: Theme.spacingS
            StyledText {
                width: !addButton.visible || header.width < Theme.fontSizeMedium * 26 ? header.width
                    : Math.max(0, header.width - addButton.width - header.spacing)
                height: Math.max(implicitHeight, addButton.visible ? addButton.height : 0)
                verticalAlignment: Text.AlignVCenter
                text: root.tr(root.headings[root.page] ?? "")
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.Wrap
            }
            DButton {
                id: addButton
                objectName: "digitalActivityAddDevice"
                visible: root.browsing
                maximumWidth: header.width
                variant: "filled"
                iconName: "add"
                buttonHeight: Theme.buttonHeightXS
                text: root.tr("Add device")
                onClicked: root.open("detect")
            }
        }
        StyledText {
            width: parent.width
            visible: root.error !== ""
            color: Theme.error
            text: root.error
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Column {
            width: parent.width
            spacing: Theme.spacingS
            visible: root.browsing || root.page === "merge"
            AppSearchField {
                width: parent.width
                visible: root.browsing && root.catalog.devices.length > 0
                labelText: root.tr("Search devices")
                onTextChanged: root.searchQuery = text
            }
            AppSearchField {
                width: parent.width
                visible: root.page === "merge" && root.compatible.length > 0
                labelText: root.tr("Search devices")
                text: root.mergeSearchQuery
                onTextChanged: if (visible) root.mergeSearchQuery = text
            }
            StyledText {
                objectName: "digitalActivityNoDevices"
                width: parent.width
                visible: root.browsing && !root.catalog.devices.length
                text: root.tr(root.loaded ? "No saved devices" : "Loading devices…")
                color: Theme.surfaceVariantText
                wrapMode: Text.Wrap
            }
            Repeater {
                model: root.browsing ? root.visibleDevices : root.page === "merge" ? root.visibleMergeCandidates : []
                DeviceListRow {
                    required property var modelData
                    objectName: selecting ? "digitalActivityMergeCandidate" : "digitalActivitySavedDevice"
                    width: body.width
                    device: modelData
                    selecting: root.page === "merge"
                    checkedForMerge: selecting && root.mergeMembers.some(member => member.id === modelData.id)
                    enabled: !root.pending
                    onClicked: selecting ? root.toggleMerge(modelData) : root.showDevice(modelData)
                }
            }
        }
        Column {
            width: parent.width
            spacing: Theme.spacingS
            visible: root.page === "detect"
            StyledText {
                objectName: "digitalActivityNoDetections"
                width: parent.width
                visible: !root.catalog.detections.length
                text: root.tr(root.collectorMessages[root.collectorState] ?? (root.loaded ? "No new devices detected" : "Looking for devices…"))
                color: Theme.surfaceVariantText
                wrapMode: Text.Wrap
            }
            DButton {
                visible: !!root.collectorMessages[root.collectorState]
                variant: "text"
                maximumWidth: parent.width
                iconName: "settings"
                text: root.tr("Collector settings")
                onClicked: root.collectorSetupRequested()
            }
            Repeater {
                model: parent.visible ? root.catalog.detections : []
                DeviceDetectionCard {
                    required property var modelData
                    objectName: "digitalActivityDetection"
                    width: body.width
                    detection: modelData
                    onAddRequested: root.begin("add", modelData)
                }
            }
        }
        Loader {
            width: parent.width
            active: root.page === "detail" && !!root.detailDevice
            visible: active
            sourceComponent: DeviceDetailPane {
                device: root.detailDevice
                busy: !!root.pending
                canMerge: root.compatible.length > 0
                onDeleteRequested: root.begin("delete", null)
                onEditRequested: root.begin("edit", null)
                onActivityRequested: root.activityRequested(root.detailDevice)
                onMergeRequested: root.begin("merge", null)
                onSeparateRequested: identity => root.begin("separate", identity)
            }
        }
        DCard {
            objectName: "digitalActivityDeviceDeleteConfirmation"
            width: parent.width
            visible: root.page === "delete"
            implicitHeight: deleteBody.implicitHeight + 2 * pad
            Column {
                id: deleteBody
                width: parent.width
                spacing: Theme.spacingS
                StyledText {
                    width: parent.width
                    text: root.draft?.name ?? ""
                    textFormat: Text.PlainText
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.Wrap
                }
                StyledText {
                    width: parent.width
                    text: root.tr("Permanently deletes this device and its activity.")
                    color: Theme.surfaceVariantText
                    wrapMode: Text.Wrap
                }
                Flow {
                    width: parent.width
                    spacing: Theme.spacingS
                    DButton {
                        id: cancelDelete
                        objectName: "digitalActivityDeviceDeleteCancel"
                        maximumWidth: parent.width
                        variant: "text"
                        buttonHeight: Theme.buttonHeightXS
                        text: root.tr("Cancel")
                        enabled: !root.pending
                        onClicked: root.handleEscape()
                    }
                    DButton {
                        objectName: "digitalActivityDeviceDeleteConfirm"
                        maximumWidth: parent.width
                        variant: "filled"
                        danger: true
                        buttonHeight: Theme.buttonHeightXS
                        iconName: "delete_outline"
                        text: root.tr("Delete device")
                        enabled: !root.pending && !!root.draft && !!root.detailDevice
                        onClicked: root.submit()
                    }
                }
            }
        }
        Loader {
            id: nameForm
            width: parent.width
            active: ["add", "edit", "merge", "separate"].includes(root.page)
            visible: active
            sourceComponent: DeviceNameForm {
                name: root.draft?.name ?? ""
                actionLabel: root.tr(({add: "Add", edit: "Save", merge: "Merge", separate: "Separate"})[root.page] ?? "")
                canSubmit: root.page !== "merge" || root.mergeMembers.length > 1
                busy: !!root.pending
                deviceKind: root.page === "add" || root.page === "edit" ? root.draft?.kind ?? "" : ""
                onAccepted: (label, kind) => root.submit(label, kind)
                onCancelled: root.handleEscape()
            }
        }
    }
}
