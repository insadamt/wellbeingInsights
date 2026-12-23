// Everything about one device in one place: name, type, the hardware it stands for, combining, separating and
// deleting it. Also adds a newly detected device, either as a new one or as one that is saved already and shows up under
// another identity, as every device does on another computer. Every change is checked by the helper against
// `membership`, so an outdated sheet cannot overwrite a device that changed meanwhile.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels
import "Presentation.js" as Dates
import "Status.js" as Status
import "Tone.js" as Tone

Sheet {
    id: root
    objectName: "digitalActivityDeviceSheet"
    property var controller: null
    property var catalog: ({devices: [], detections: []})
    // "add", "edit", "combine", "separate" or "delete"
    property string step: "edit"
    property string deviceId: ""
    property string hardwareId: ""
    property var chosenDevices: []
    // Saved device the new hardware continues; empty while it is a new device.
    property string knownId: ""
    // One was added and the next is offered; a new computer brings several at once.
    property bool addedOne: false
    property string kind: ""
    property string pending: ""
    readonly property var device: catalog.devices.find(item => item.id === deviceId) ?? null
    readonly property var detection: catalog.detections.find(item => item.id === hardwareId) ?? null
    readonly property var alike: device ? catalog.devices.filter(item => item.id !== deviceId && item.kind === device.kind) : []
    // Saved devices the new hardware could be, the likely one first.
    readonly property var known: step === "add" && detection ? catalog.devices.filter(item => item.kind === kind).sort((a, b) => Labels.continues(b, detection) - Labels.continues(a, detection)) : []
    readonly property var continued: known.find(item => item.id === knownId) ?? null
    readonly property string collectorState: controller?.keyboardState ?? "unavailable"
    // A change was saved; the list behind should show it without waiting for its next background refresh.
    signal saved()
    readonly property bool changed: device !== null && (nameField.text.trim() !== device.name || kind !== device.kind)
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function connection(identity) { return identity.connector || (identity.transport === "unknown" ? tr("Built in or unknown connection") : tr(Labels.transport(identity.transport))); }

    function standing(device) {
        const seen = device.identities.map(item => item.last_seen ?? "").sort().pop();
        const here = device.identities.some(item => item.status === "connected");
        return [Labels.transports(device).filter(value => value !== "unknown").map(value => tr(Labels.transport(value))).join(", "),
            here ? tr("Connected") : seen ? tr("Seen %1").arg(Dates.since(seen, new Date(), text => tr(text), Qt.locale())) : ""].filter(part => part).join(" · ");
    }

    title: step === "add" ? tr("Add a device") : step === "combine" ? tr("Same device as") : step === "separate" ? tr("Separate hardware") : step === "delete" ? tr("Delete device") : device?.name ?? ""
    nested: step !== "add" && step !== "edit"
    busy: pending !== ""
    danger: step === "delete"
    cancelText: addedOne ? tr("Done") : tr("Cancel")
    primaryName: "digitalActivityDeviceConfirm"
    primaryText: step === "add" ? tr("Add") : step === "combine" ? tr("Combine") : step === "separate" ? tr("Separate") : step === "delete" ? tr("Delete device") : tr("Save")
    primaryEnabled: step === "add" ? detection !== null && (continued !== null || nameField.text.trim() !== "") : step === "combine" ? chosenDevices.length > 0
        : step === "separate" ? nameField.text.trim() !== "" : step === "delete" ? device !== null : changed && nameField.text.trim() !== ""
    hint: step === "add" ? detection ? tr("Enter a name") : catalog.detections.length ? tr("Choose a device") : "" : step === "combine" ? tr("Choose at least one") : step === "edit" && nameField.text.trim() !== "" ? "" : tr("Enter a name")
    firstField: step === "delete" || step === "combine" ? null : nameField
    onReturned: show("edit")

    function show(next) {
        step = next;
        error = "";
        chosenDevices = [];
        nameField.text = next === "separate" ? device?.identities.find(item => item.id === hardwareId)?.name ?? "" : next === "add" ? "" : device?.name ?? "";
        kind = device?.kind ?? "";
        if (next !== "delete" && next !== "combine" && next !== "add") nameField.forceActiveFocus();
    }
    function openAdd() {
        addedOne = false;
        deviceId = "";
        hardwareId = "";
        show("add");
        if (catalog.detections.length === 1) choose(catalog.detections[0]);
        open();
    }
    function openDevice(id) { deviceId = id; hardwareId = ""; show("edit"); open(); }
    function choose(found) {
        hardwareId = found.id;
        nameField.text = found.name;
        kind = found.kind;
        knownId = catalog.devices.find(item => Labels.continues(item, found))?.id ?? "";
    }
    onAccepted: {
        error = "";
        const reviewed = device ? {device: device.id, membership: device.membership} : {};
        const name = nameField.text.trim();
        const request = {
            add: ["device_add", continued ? {hardware: hardwareId, device: continued.id, membership: continued.membership} : {hardware: hardwareId, name: name, kind: kind}],
            edit: ["device_update", Object.assign({}, reviewed, {name: name, kind: kind})],
            combine: ["device_merge", {name: device?.name, members: [device].concat(alike.filter(item => chosenDevices.includes(item.id))).map(item => ({id: item?.id, membership: item?.membership}))}],
            separate: ["device_separate", Object.assign({}, reviewed, {hardware: hardwareId, name: name})],
            delete: ["device_delete", reviewed]
        }[step];
        pending = controller.runAction(request[0], "", true, request[1]);
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) {
            if (key !== root.pending) return;
            root.pending = "";
            root.saved();
            // Combining or separating leaves the device open, and more new hardware waits for its turn; else it is finished.
            const next = operation === "device_add" ? root.catalog.detections.find(item => item.id !== root.hardwareId) : undefined;
            if (["device_merge", "device_separate"].includes(operation)) { root.deviceId = result.selection; root.show("edit"); }
            else if (next) { root.addedOne = true; root.show("add"); root.choose(next); }
            else root.close();
        }
        function onActionFailed(operation, message, key) { if (key === root.pending) { root.pending = ""; root.error = message; } }
    }

    // ===== Add =====
    Column {
        width: parent.width
        visible: root.step === "add"
        spacing: Theme.spacingXS
        Notice {
            width: parent.width
            visible: text !== ""
            text: Status.isFault(root.collectorState) ? root.tr(Status.message("keyboard", root.collectorState)) : ""
            fault: true
        }
        EmptyState {
            objectName: "digitalActivityNoDetections"
            width: parent.width
            visible: root.catalog.detections.length === 0 && !Status.isFault(root.collectorState)
            iconName: "sensors"
            text: root.tr("No new device yet. Connect it, then press a key, click or move it. It appears here by itself.")
        }
        Repeater {
            model: root.step === "add" ? root.catalog.detections : []
            ChoiceRow {
                required property var modelData
                objectName: "digitalActivityDetection"
                text: modelData.name
                detail: root.tr(Labels.kind(modelData.kind)) + " · " + root.connection(modelData)
                iconName: Labels.icon(modelData.kind)
                chosen: root.hardwareId === modelData.id
                onClicked: root.choose(modelData)
            }
        }
    }
    // Until this device was used here, its history is on a saved one.
    Column {
        width: parent.width
        visible: root.known.length > 0
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Same device as"); note: root.tr("A device shows up as new on another computer or over another connection. Choose the saved one to go on with its history.") }
        ChoiceRow { objectName: "digitalActivityNewDevice"; text: root.tr("None, it is new"); iconName: "add"; chosen: root.continued === null; onClicked: root.knownId = "" }
        Repeater {
            model: root.known
            ChoiceRow {
                required property var modelData
                objectName: "digitalActivityKnownDevice"
                text: modelData.name
                detail: root.standing(modelData)
                iconName: Labels.icon(modelData.kind)
                chosen: root.knownId === modelData.id
                onClicked: root.knownId = modelData.id
            }
        }
    }
    // ===== Name and type =====
    Field {
        id: nameField
        objectName: "digitalActivityDeviceName"
        visible: root.step === "edit" || root.step === "separate" || root.step === "add" && root.detection !== null && root.continued === null
        labelText: root.tr("Name")
        maximumLength: 120
        enabled: !root.busy
        onAccepted: root.submit()
    }
    SegmentedControl {
        objectName: "digitalActivityDeviceType"
        width: parent.width
        fill: true
        visible: (root.step === "edit" || root.step === "add" && root.detection !== null && root.continued === null) && root.kind !== "screen"
        options: ["keyboard", "mouse", "touchpad"].map(kind => ({value: kind, label: root.tr(Labels.kind(kind)), icon: Labels.icon(kind)}))
        value: root.kind
        onChosen: value => root.kind = value
    }
    // ===== Linked hardware =====
    Column {
        objectName: "digitalActivityLinkedIdentities"
        width: parent.width
        visible: root.step === "edit"
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Hardware"); note: root.tr("One device can appear as several pieces of hardware, for example over USB and Bluetooth.") }
        Repeater {
            model: root.device?.identities ?? []
            ChoiceRow {
                required property var modelData
                objectName: "digitalActivityLinkedIdentity"
                mode: ""
                text: modelData.name
                detail: root.connection(modelData)
                iconName: Labels.transportIcon(modelData.transport) === "help_outline" ? Labels.icon(modelData.kind) : Labels.transportIcon(modelData.transport)
                actionText: (root.device?.identities.length ?? 0) > 1 ? root.tr("Separate") : ""
                onActionRequested: { root.hardwareId = modelData.id; root.show("separate"); }
            }
        }
    }
    Column {
        width: parent.width
        visible: root.step === "edit"
        spacing: Theme.spacingXS
        DButton { objectName: "digitalActivityDeviceMerge"; visible: root.alike.length > 0; variant: "text"; textColor: Theme.surfaceText; iconName: "merge"; text: root.tr("Combine with another device"); enabled: !root.busy; onClicked: root.show("combine") }
        DButton { objectName: "digitalActivityDeviceDelete"; variant: "text"; textColor: Tone.increase(Theme); iconName: "delete"; text: root.tr("Delete device"); enabled: !root.busy; onClicked: root.show("delete") }
    }
    // ===== Combine =====
    Column {
        width: parent.width
        visible: root.step === "combine"
        spacing: Theme.spacingXS
        Repeater {
            model: root.step === "combine" ? root.alike : []
            ChoiceRow {
                required property var modelData
                objectName: "digitalActivityMergeCandidate"
                mode: "many"
                text: modelData.name
                detail: Labels.transports(modelData).map(value => root.tr(Labels.transport(value))).join(", ")
                iconName: Labels.icon(modelData.kind)
                chosen: root.chosenDevices.includes(modelData.id)
                onClicked: root.chosenDevices = chosen ? root.chosenDevices.filter(id => id !== modelData.id) : root.chosenDevices.concat(modelData.id)
            }
        }
    }
    // ===== Delete =====
    StyledText {
        horizontalAlignment: Text.AlignLeft
        width: parent.width
        visible: root.step === "delete"
        text: root.tr("“%1” and everything recorded with it will be deleted. This cannot be undone.").arg(root.device?.name ?? "")
        textFormat: Text.PlainText
    }
}
