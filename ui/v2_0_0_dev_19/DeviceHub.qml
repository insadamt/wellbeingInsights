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
    readonly property int maxMergeCandidates: 63
    readonly property int mergeSelectionCount: Math.max(0, mergeMembers.length - 1)
    readonly property bool allMergeCandidatesSelected: visibleMergeCandidates.length > 0 && matchingUnselected.length === 0
    readonly property bool mergeLimitReached: mergeSelectionCount >= maxMergeCandidates
    property var catalog: ({devices: [], detections: []})
    property bool loaded: false
    property string token: ""
    property int serial: 0
    property string pending: ""
    property string error: ""
    property real browserY: 0
    property string searchQuery: ""
    property string mergeSearchQuery: ""
    readonly property var visibleDevices: filterDevices(catalog.devices, searchQuery)
    readonly property var visibleMergeCandidates: filterDevices(compatible, mergeSearchQuery)
    readonly property var matchingUnselected: visibleMergeCandidates.filter(device =>
        !mergeMembers.some(member => member.id === device.id))
    readonly property var savedSections: [
        {kind: "keyboard", label: tr("Keyboards")},
        {kind: "mouse", label: tr("Mice")},
        {kind: "touchpad", label: tr("Touchpads")},
        {kind: "screen", label: tr("Screens")}
    ].map(section => ({kind: section.kind, label: section.label,
        devices: visibleDevices.filter(device => device.kind === section.kind)})).filter(section => section.devices.length > 0)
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

    function filterDevices(devices, query) {
        return devices.filter(device => Labels.matches(device, query, root.tr));
    }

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
            else if (next === "merge") mergeSearch.forceActiveFocus();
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
        if (action === "merge") mergeSearch.clear();
        open(action);
    }
    function toggleMerge(device) {
        const selected = mergeMembers.some(member => member.id === device.id);
        if (!selected && mergeLimitReached) return;
        mergeMembers = selected ? mergeMembers.filter(member => member.id !== device.id)
            : [...mergeMembers, {id: device.id, membership: device.membership}];
    }
    function toggleAllMergeCandidates() {
        if (!mergeMembers.length || !visibleMergeCandidates.length) return;
        if (allMergeCandidatesSelected) {
            mergeMembers = mergeMembers.filter((member, index) => index === 0 ||
                !visibleMergeCandidates.some(device => device.id === member.id));
        } else if (mergeSelectionCount + matchingUnselected.length <= maxMergeCandidates) {
            mergeMembers = [...mergeMembers, ...matchingUnselected.map(device => ({id: device.id, membership: device.membership}))];
        }
    }
    function submit(label, kind) {
        if (pending || !draft || !["add", "edit", "merge", "separate", "delete"].includes(page)) return;
        const action = "device_" + (page === "edit" ? "update" : page);
        if (page === "merge" && (mergeMembers.length < 2 || mergeMembers.length > maxMergeCandidates + 1)) return;
        const request = page === "merge" ? {name: draft.name, members: mergeMembers}
            : page === "delete" ? {device: draft.device, membership: draft.membership}
            : Object.assign({}, draft, {name: label, kind: kind});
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
        StyledText {
            width: parent.width
            visible: !root.browsing && root.page !== "detail" && root.page !== "merge"
            text: root.tr(root.headings[root.page] ?? "")
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.Wrap
        }
        Column {
            id: deviceToolbar
            objectName: "digitalActivityDeviceToolbar"
            width: parent.width
            visible: root.browsing
            spacing: Theme.spacingM
            Flow {
                id: libraryHeader
                objectName: "digitalActivityDeviceLibraryHeader"
                width: parent.width
                spacing: Theme.spacingM
                readonly property bool stacked: width < Math.max(330, addButton.width + Theme.fontSizeMedium * 15)
                Column {
                    id: libraryHeading
                    width: libraryHeader.stacked ? libraryHeader.width
                        : Math.max(0, libraryHeader.width - addButton.width - libraryHeader.spacing)
                    spacing: Theme.spacingXS
                    StyledText {
                        objectName: "digitalActivityDeviceLibraryTitle"
                        width: parent.width
                        text: root.tr("Manage devices")
                        font.pixelSize: Theme.fontSizeXLarge
                        font.weight: Font.Bold
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        width: parent.width
                        visible: root.loaded
                        text: root.catalog.devices.length === 1 ? root.tr("1 saved device")
                            : root.tr("%1 saved devices").arg(root.catalog.devices.length.toLocaleString(Qt.locale(), "f", 0))
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        wrapMode: Text.Wrap
                    }
                }
                Item {
                    width: addButton.width
                    height: libraryHeader.stacked ? addButton.height : Math.max(addButton.height, libraryHeading.height)
                    DButton {
                        id: addButton
                        anchors.verticalCenter: parent.verticalCenter
                        objectName: "digitalActivityAddDevice"
                        maximumWidth: libraryHeader.width
                        variant: "filled"
                        iconName: "add"
                        buttonHeight: Theme.buttonHeightS
                        text: root.tr("Add device")
                        onClicked: root.open("detect")
                    }
                }
            }
            AppSearchField {
                objectName: "digitalActivityDeviceSearch"
                width: parent.width
                placeholderText: root.tr("Search devices")
                outlined: true
                controlHeight: 44
                onTextChanged: root.searchQuery = text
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
            spacing: Theme.spacingM
            visible: root.browsing
            StyledText {
                objectName: "digitalActivityNoDevices"
                width: parent.width
                visible: root.visibleDevices.length === 0
                text: root.tr(!root.loaded ? "Loading devices…" : root.catalog.devices.length ? "No matching devices" : "No saved devices")
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                wrapMode: Text.Wrap
            }
            Repeater {
                model: root.browsing ? root.savedSections : []
                Column {
                    id: section
                    objectName: "digitalActivityDeviceSection"
                    required property var modelData
                    width: body.width
                    spacing: Theme.spacingS
                    Row {
                        width: parent.width
                        spacing: Theme.spacingS
                        StyledText {
                            width: Math.max(0, parent.width - countLabel.implicitWidth - parent.spacing)
                            text: section.modelData.label
                            color: Theme.withAlpha(Theme.surfaceText, 0.62)
                            font.pixelSize: Theme.fontSizeSmall
                            elide: Text.ElideRight
                        }
                        StyledText {
                            id: countLabel
                            text: section.modelData.devices.length.toLocaleString(Qt.locale(), "f", 0)
                            color: Theme.withAlpha(Theme.surfaceText, 0.62)
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                    Repeater {
                        model: section.modelData.devices
                        DeviceListRow {
                            required property var modelData
                            objectName: "digitalActivitySavedDevice"
                            width: section.width
                            device: modelData
                            libraryCard: true
                            enabled: !root.pending
                            onClicked: root.showDevice(modelData)
                        }
                    }
                }
            }
        }
        Column {
            objectName: "digitalActivityMergePage"
            width: parent.width
            spacing: Math.max(16, Theme.spacingM)
            visible: root.page === "merge" && !!root.detailDevice
            StyledText {
                width: parent.width
                text: root.tr("Merge devices")
                font.pixelSize: parent.width >= 420 ? 30 : Theme.fontSizeXLarge
                font.weight: Font.Bold
                wrapMode: Text.Wrap
            }
            Column {
                width: parent.width
                spacing: Theme.spacingS
                StyledText { text: root.tr("Primary device"); color: Theme.withAlpha(Theme.surfaceText, 0.62) }
                Loader {
                    width: parent.width
                    active: root.page === "merge" && !!root.detailDevice
                    sourceComponent: DeviceListRow {
                        objectName: "digitalActivityMergePrimary"
                        device: root.detailDevice
                        libraryCard: true
                        mergePrimary: true
                        enabled: false
                    }
                }
            }
            Column {
                width: parent.width
                spacing: Theme.spacingS
                AppSearchField {
                    id: mergeSearch
                    objectName: "digitalActivityMergeSearch"
                    width: parent.width
                    placeholderText: root.tr("Search devices")
                    outlined: true
                    controlHeight: 44
                    onTextChanged: root.mergeSearchQuery = text
                }
                Row {
                    id: mergeTools
                    width: parent.width
                    spacing: Theme.spacingXS
                    StyledText {
                        width: Math.max(0, parent.width - bulkSelect.width - selectionLabel.implicitWidth - 2 * parent.spacing)
                        text: root.tr("Select devices")
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    StyledText {
                        id: selectionLabel
                        objectName: "digitalActivityMergeCount"
                        text: root.tr("%1 selected").arg(root.mergeSelectionCount.toLocaleString(Qt.locale(), "f", 0))
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    DButton {
                        id: bulkSelect
                        objectName: "digitalActivityMergeSelectAll"
                        variant: "text"
                        buttonHeight: Theme.buttonHeightXS
                        maximumWidth: mergeTools.width * 0.42
                        text: root.tr(root.mergeSearchQuery.trim()
                            ? (root.allMergeCandidatesSelected ? "Clear matches" : "Select matches")
                            : (root.allMergeCandidatesSelected ? "Clear selection" : "Select all"))
                        enabled: !root.pending && root.visibleMergeCandidates.length > 0 && (root.allMergeCandidatesSelected
                            || root.mergeSelectionCount + root.matchingUnselected.length <= root.maxMergeCandidates)
                        onClicked: root.toggleAllMergeCandidates()
                    }
                }
                StyledText {
                    width: parent.width
                    visible: root.visibleMergeCandidates.length === 0 || root.mergeLimitReached
                    text: !root.compatible.length ? root.tr("No compatible devices")
                        : !root.visibleMergeCandidates.length ? root.tr("No matching devices")
                        : root.tr("You can select up to %1 devices at a time").arg(root.maxMergeCandidates)
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    wrapMode: Text.Wrap
                }
                Repeater {
                    model: root.page === "merge" ? root.visibleMergeCandidates : []
                    DeviceListRow {
                        required property var modelData
                        objectName: "digitalActivityMergeCandidate"
                        width: body.width
                        device: modelData
                        libraryCard: true
                        selecting: true
                        checkedForMerge: root.mergeMembers.some(member => member.id === modelData.id)
                        enabled: !root.pending && (!root.mergeLimitReached || checkedForMerge)
                        onClicked: root.toggleMerge(modelData)
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.withAlpha(Theme.surfaceText, 0.15)
            }
            Flow {
                width: parent.width
                layoutDirection: I18n.isRtl ? Qt.LeftToRight : Qt.RightToLeft
                spacing: Theme.spacingS
                DButton {
                    objectName: "digitalActivityMergeConfirm"
                    maximumWidth: parent.width
                    variant: "filled"
                    iconName: "merge"
                    text: root.tr("Merge devices")
                    enabled: !root.pending && root.mergeSelectionCount > 0
                    onClicked: root.submit()
                }
                DButton {
                    objectName: "digitalActivityMergeCancel"
                    maximumWidth: parent.width
                    variant: "text"
                    text: root.tr("Cancel")
                    enabled: !root.pending
                    onClicked: root.handleEscape()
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
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
                onEditRequested: root.begin("edit", null)
                onActivityRequested: root.activityRequested(root.detailDevice)
                onMergeRequested: root.begin("merge", null)
                onDeleteRequested: root.begin("delete", null)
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
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
            active: ["add", "edit", "separate"].includes(root.page)
            visible: active
            sourceComponent: DeviceNameForm {
                name: root.draft?.name ?? ""
                actionLabel: root.tr(({add: "Add", edit: "Save", separate: "Separate"})[root.page] ?? "")
                busy: !!root.pending
                deviceKind: root.page === "add" || root.page === "edit" ? root.draft?.kind ?? "" : ""
                onAccepted: (label, kind) => root.submit(label, kind)
                onCancelled: root.handleEscape()
            }
        }
    }
}
