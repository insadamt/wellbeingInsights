// Browses and merges saved devices using the daemon catalog, with separate flows for adding and editing.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as DeviceLabels

ActivityFormScroll {
    id: root
    property var controller: null
    property bool live: false
    property bool pointingOnly: false
    property bool showBack: false
    property bool externalBack: false
    readonly property string backDestination: pending ? "" : editorMode
        ? I18n.trFor("wellbeingInsights", editor.item?.backLabel ?? "Back to devices")
        : detailId ? I18n.trFor("wellbeingInsights", "Back to devices")
        : merging ? I18n.trFor("wellbeingInsights", "Back to devices")
        : showBack ? I18n.trFor("wellbeingInsights", "Back to keyboard statistics") : ""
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
    property bool loaded: false
    property alias search: deviceSearch.text
    readonly property bool browsing: !editorMode && !detailId
    property string typeFilter: "all"
    property string statusFilter: "all"
    property string detailId: ""
    readonly property var detailDevice: catalog.devices.find(device => device.id === detailId) ?? null
    readonly property var kindKeys: ["keyboard", "mouse", "touchpad"]
    readonly property var visibleDevices: savedDevices.filter(device => matches(device.name, device.kind, device.status))
    readonly property var savedDevices: catalog.devices.filter(device => !pointingOnly || device.kind !== "keyboard")
    function connectionStatus(connection) {
        return connection.uncertain && connection.status === "connected" ? "unavailable" : connection.status;
    }
    function focusSearch() {
        if (browsing) deviceSearch.focusSearch();
    }
    function matches(name, kind, status) {
        return (typeFilter === "all" || typeFilter === kind) && (statusFilter === "all" || statusFilter === status)
            && (!search.trim() || (name + " " + deviceKind(kind)).toLocaleLowerCase().includes(search.trim().toLocaleLowerCase()));
    }
    function deviceKind(kind) {
        return I18n.trFor("wellbeingInsights", DeviceLabels.kind(kind));
    }
    function showDevice(device) {
        browserY = contentY;
        detailId = device.id;
        contentY = 0;
    }
    function returnToLibrary() {
        detailId = "";
        Qt.callLater(() => { if (!root.detailId && !root.editorMode) root.contentY = Math.min(root.browserY, Math.max(0, root.contentHeight - root.height)); });
    }
    property string token: ""
    property int serial: 0
    property string pending: ""
    property string error: ""
    property string editorMode: ""
    property var editing: null
    property real browserY: 0
    function closeEditor() {
        editorMode = "";
        Qt.callLater(() => { if (!root.editorMode) root.contentY = Math.min(root.browserY, Math.max(0, root.contentHeight - root.height)); });
    }
    property bool merging: false
    property var mergeMembers: []
    property string mergeName: ""
    property string mergeKind: ""
    readonly property var selectedDevices: mergeMembers.map(id => savedDevices.find(device => device.id === id)).filter(Boolean)
    readonly property var mergeKinds: [...new Set(selectedDevices.map(device => device.kind))]
    readonly property string resultingKind: mergeKinds.includes(mergeKind) ? mergeKind : (mergeKinds[0] ?? "")
    function startMerge(device) {
        search = "";
        typeFilter = "all";
        statusFilter = "all";
        merging = true;
        if (device) {
            toggleMergeDevice(device);
            detailId = "";
        }
        contentY = 0;
    }
    function stopMerge() {
        merging = false;
        mergeMembers = [];
        mergeName = "";
        mergeKind = "";
        error = "";
    }
    function toggleMergeDevice(device) {
        if (mergeMembers.includes(device.id)) {
            mergeMembers = mergeMembers.filter(id => id !== device.id);
            if (!mergeMembers.length) {
                mergeName = "";
                mergeKind = "";
            }
        } else {
            if (!mergeMembers.length) {
                mergeName = device.name;
                mergeKind = device.kind;
            }
            mergeMembers = [...mergeMembers, device.id];
        }
    }
    objectName: "digitalActivityDeviceHub"
    contentHeight: body.implicitHeight + Theme.spacingM

    function refresh() {
        if (!live || !controller) return;
        token = "devices:" + Date.now() + ":" + (++serial);
        controller.requestOperation({operation: "device_catalog", request_token: token}, pointingOnly ? "pointingDevices" : "allDevices");
    }
    function submit(request) {
        if (pending) return;
        error = "";
        pending = controller.runAction(request.operation, "", true, request);
    }
    function handleEscape() {
        if (pending) return true;
        if (editorMode) { if (!editor.item?.goBack()) closeEditor(); return true; }
        if (merging) { stopMerge(); return true; }
        if (detailId) { returnToLibrary(); return true; }
        return false;
    }
    function begin(mode, device) {
        if (browsing) browserY = contentY;
        error = "";
        editing = device || null;
        editorMode = mode;
        contentY = 0;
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
            if (result?.request_token === root.token) { root.catalog = result; root.loaded = true; }
        }
        function onActionCompleted(operation, result, key) {
            if (key !== root.pending) return;
            root.pending = "";
            if (operation === "device_update" && root.detailId) {
                root.editorMode = "";
                root.contentY = 0;
            } else {
                root.closeEditor();
                root.detailId = "";
            }
            if (root.merging) root.stopMerge();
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

        Column {
            width: parent.width
            visible: root.browsing
            spacing: Theme.spacingXS
            ActivityBackButton { visible: root.showBack && !root.externalBack; destinationLabel: root.backDestination; onClicked: root.backRequested() }
            Flow {
                id: deviceHeader
                width: parent.width
                spacing: Theme.spacingS
                StyledText {
                    readonly property bool stacked: deviceHeader.width < headerActions.width + Theme.fontSizeMedium * 17
                    width: stacked || !headerActions.visible ? deviceHeader.width
                        : Math.max(0, deviceHeader.width - headerActions.width - deviceHeader.spacing)
                    height: stacked || !headerActions.visible ? implicitHeight : Math.max(implicitHeight, headerActions.height)
                    verticalAlignment: Text.AlignVCenter
                    text: I18n.trFor("wellbeingInsights", root.pointingOnly ? "Pointing devices" : "Manage devices")
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.Wrap
                }
                Flow {
                    id: headerActions
                    visible: !root.merging
                    width: Math.min(deviceHeader.width, addDeviceBtn.width + (mergeDeviceBtn.visible ? spacing + mergeDeviceBtn.width : 0))
                    height: implicitHeight
                    spacing: Theme.spacingS
                    DButton {
                        id: addDeviceBtn
                        maximumWidth: deviceHeader.width
                        text: I18n.trFor("wellbeingInsights", "Add device")
                        iconName: "add"
                        variant: "filled"
                        buttonHeight: Theme.buttonHeightXS
                        enabled: !root.pending
                        onClicked: root.begin("add", null)
                    }
                    DButton {
                        id: mergeDeviceBtn
                        maximumWidth: deviceHeader.width
                        text: I18n.trFor("wellbeingInsights", "Merge devices")
                        variant: "text"
                        buttonHeight: Theme.buttonHeightXS
                        visible: root.savedDevices.length > 1
                        enabled: !root.pending
                        onClicked: root.startMerge(null)
                    }
                }
            }
        }

        StyledText {
            width: parent.width
            visible: root.error !== ""
            text: root.error
            textFormat: Text.PlainText
            color: Theme.error
            wrapMode: Text.WordWrap
        }
        Rectangle {
            id: collectorNotice
            width: parent.width
            visible: !!root.collectorMessages[root.collectorState] && (!root.editorMode || root.editorMode === "add" && editor.item?.step === 0 && !editor.item.candidates.length)
            implicitHeight: collectorRow.implicitHeight + Theme.spacingS * 2
            radius: Math.min(8, Theme.cornerRadius)
            color: Theme.withAlpha(Theme.outline, 0.12)
            border.width: Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.outline, 0.25)
            Flow {
                id: collectorRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Theme.spacingM
                spacing: Theme.spacingS
                StyledText {
                    width: Math.max(0, collectorRow.width - (collectorBtn.visible && collectorRow.width >= Theme.fontSizeMedium * 31
                        ? collectorBtn.width + collectorRow.spacing : 0))
                    text: I18n.trFor("wellbeingInsights", root.collectorMessages[root.collectorState] ?? "")
                    wrapMode: Text.WordWrap
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall
                }
                DButton {
                    id: collectorBtn
                    maximumWidth: collectorRow.width
                    buttonHeight: Theme.buttonHeightXS
                    variant: "text"
                    visible: ["incompatible", "setup_required", "permission_denied", "unavailable", "disabled"].includes(root.collectorState)
                    text: I18n.trFor("wellbeingInsights", "Collector settings")
                    iconName: "settings"
                    onClicked: root.collectorSetupRequested()
                }
            }
        }

        Column {
            width: parent.width
            visible: root.browsing
            spacing: Theme.spacingS

            DeviceMergePanel {
                width: parent.width
                visible: root.merging
                busy: !!root.pending
                selectedCount: root.selectedDevices.length
                kinds: root.mergeKinds
                selectedKind: root.resultingKind
                deviceName: root.mergeName
                canMerge: !busy && selectedCount >= 2 && selectedCount === root.mergeMembers.length && deviceName.trim() !== ""
                onNameEdited: name => root.mergeName = name
                onKindEdited: kind => root.mergeKind = kind
                onAccepted: root.submit({operation: "device_merge", name: deviceName.trim(),
                    kind: selectedKind, members: root.mergeMembers})
                onCancelled: root.stopMerge()
            }

            Flow {
                id: filters
                width: parent.width
                spacing: Theme.spacingS
                readonly property bool compact: width < Theme.fontSizeMedium * 37
                AppSearchField {
                    id: deviceSearch
                    objectName: "digitalActivityDeviceSearch"
                    width: filters.compact ? filters.width : Math.max(0, filters.width - typeControl.width - statusControl.width - filters.spacing * 2)
                    height: typeControl.height
                    controlHeight: height
                    cornerRadius: Math.min(8, Theme.cornerRadius)
                    expressive: false
                    labelText: ""
                    placeholderText: I18n.trFor("wellbeingInsights", "Search devices…")
                    hidePlaceholderOnFocus: false
                    Accessible.name: I18n.trFor("wellbeingInsights", "Search devices")
                }
                DDropdown {
                    id: typeControl
                    objectName: "digitalActivityDeviceTypeFilter"
                    width: filters.compact ? Math.max(0, (filters.width - filters.spacing) / 2) : Theme.fontSizeMedium * 9
                    Accessible.name: I18n.trFor("wellbeingInsights", "Filter by device type")
                    options: [I18n.trFor("wellbeingInsights", "All types"), ...root.kindKeys.map(kind => root.deviceKind(kind))]
                    optionValues: ["all", ...root.kindKeys]
                    currentValue: root.typeFilter
                    onValueChanged: value => root.typeFilter = value
                }
                DDropdown {
                    id: statusControl
                    width: filters.compact ? typeControl.width : Theme.fontSizeMedium * 12
                    Accessible.name: I18n.trFor("wellbeingInsights", "Filter by connection status")
                    options: ["All statuses", "Connected", "Offline", "Status unknown"].map(label => I18n.trFor("wellbeingInsights", label))
                    optionValues: ["all", "connected", "disconnected", "unavailable"]
                    currentValue: root.statusFilter
                    onValueChanged: value => root.statusFilter = value
                }
            }

            Item { width: parent.width; height: Theme.spacingXS }
            StyledText {
                width: parent.width
                text: I18n.trFor("wellbeingInsights", "Your devices")
                font.weight: Theme.fontWeightMedium
            }
            StyledText {
                objectName: "digitalActivityNoDevices"
                width: parent.width
                visible: root.visibleDevices.length === 0
                color: Theme.surfaceVariantText
                text: I18n.trFor("wellbeingInsights", !root.loaded ? "Loading devices…"
                    : (root.search || root.statusFilter !== "all" || root.typeFilter !== "all") ? "No devices match these filters."
                    : "No saved devices.")
                wrapMode: Text.Wrap
            }
            Repeater {
                model: root.visibleDevices
                DeviceListRow {
                    required property var modelData
                    width: body.width
                    readonly property int duplicates: root.catalog.devices.filter(device => device.name === modelData.name).length
                    readonly property int duplicateIndex: root.catalog.devices.filter(device => device.name === modelData.name).findIndex(device => device.id === modelData.id) + 1
                    label: modelData.name
                    subtitle: [root.deviceKind(modelData.kind), duplicates > 1 ? I18n.trFor("wellbeingInsights", "Entry %1").arg(duplicateIndex) : "",
                        modelData.connections.length > 1 ? I18n.trFor("wellbeingInsights", "%1 linked sources").arg(modelData.connections.length) : ""].filter(Boolean).join(" · ")
                    glyph: DeviceLabels.icon(modelData.kind)
                    status: modelData.status
                    highlighted: root.mergeMembers.includes(modelData.id)
                    Accessible.selected: highlighted
                    enabled: !root.pending
                    trailingIcon: root.merging ? (highlighted ? "check_box" : "check_box_outline_blank") : "chevron_right"
                    onClicked: root.merging ? root.toggleMergeDevice(modelData) : root.showDevice(modelData)
                }
            }
        }

        Column {
            width: parent.width
            visible: !!root.detailDevice && !root.editorMode
            spacing: Theme.spacingM
            ActivityBackButton {
                visible: !root.externalBack
                destinationLabel: I18n.trFor("wellbeingInsights", "Back to devices")
                onClicked: root.returnToLibrary()
            }
            StyledText {
                width: parent.width
                text: root.detailDevice?.name ?? ""
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.Wrap
            }
            StyledText {
                width: parent.width
                text: root.detailDevice ? [root.deviceKind(root.detailDevice.kind),
                    I18n.trFor("wellbeingInsights", ({connected: "Connected", disconnected: "Offline",
                        unavailable: "Status unknown"})[root.detailDevice.status] ?? "Status unknown")].join(" · ") : ""
                color: Theme.surfaceVariantText
                wrapMode: Text.Wrap
            }
            Flow {
                width: parent.width
                spacing: Theme.spacingS
                DActionButton {
                    buttonSize: Theme.buttonHeightXS
                    iconName: "edit"
                    tooltipText: I18n.trFor("wellbeingInsights", "Edit device")
                    Accessible.name: tooltipText
                    onClicked: root.begin("edit", root.detailDevice)
                }
                DButton {
                    variant: "text"
                    buttonHeight: Theme.buttonHeightXS
                    text: I18n.trFor("wellbeingInsights", "Merge")
                    visible: root.savedDevices.length > 1
                    onClicked: root.startMerge(root.detailDevice)
                }
                DButton {
                    variant: "text"
                    buttonHeight: Theme.buttonHeightXS
                    text: I18n.trFor("wellbeingInsights", "Separate")
                    visible: (root.detailDevice?.connections.length ?? 0) > 0
                    onClicked: root.begin("separate", root.detailDevice)
                }
            }
            ArchiveSection {
                compact: true
                width: parent.width
                title: I18n.trFor("wellbeingInsights", "Linked sources")
                StyledText {
                    visible: !root.detailDevice?.connections.length
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: I18n.trFor("wellbeingInsights", "No connection details available.")
                    color: Theme.surfaceVariantText
                }
                Repeater {
                    model: root.detailDevice?.connections ?? []
                    Column {
                        id: linkedSource
                        required property var modelData
                        property bool expanded: false
                        width: body.width - Theme.spacingM * 2
                        spacing: Theme.spacingXS
                        DeviceListRow {
                            width: parent.width
                            label: linkedSource.modelData.name
                            subtitle: {
                                const label = DeviceLabels.transport(linkedSource.modelData.transport);
                                return label ? I18n.trFor("wellbeingInsights", label) : "";
                            }
                            glyph: DeviceLabels.icon(root.detailDevice?.kind)
                            trailingIcon: linkedSource.expanded ? "expand_less" : "expand_more"
                            status: root.connectionStatus(linkedSource.modelData)
                            onClicked: linkedSource.expanded = !linkedSource.expanded
                        }
                        DeviceConnection {
                            visible: linkedSource.expanded
                            width: parent.width
                            connection: linkedSource.modelData
                            busy: !!root.pending
                            onTransportChanged: mode => root.submit({operation: "device_update", device: root.detailId,
                                connection: linkedSource.modelData.id, connection_mode: mode})
                        }
                    }
                }
            }
        }
        Loader {
            id: editor
            width: parent.width
            active: root.editorMode !== ""
            onLoaded: item.focusStart()
            sourceComponent: DeviceEditor {
                externalBack: root.externalBack
                width: parent.width
                catalog: root.catalog
                loaded: root.loaded
                pointingOnly: root.pointingOnly
                mode: root.editorMode
                editing: root.editing
                busy: root.pending !== ""
                onSubmitted: request => root.submit(request)
                onCancelled: root.closeEditor()
                onStepChanged: root.contentY = 0
            }
        }
    }
}
