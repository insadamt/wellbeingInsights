// Adds one detected connection or edits a saved device. Uses the daemon catalog and native DMS controls.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as DeviceLabels

Column {
    id: root
    objectName: "digitalActivityDeviceEditor"
    required property var catalog
    property bool loaded: false
    property bool busy: false
    property bool externalBack: false
    property bool pointingOnly: false
    property string mode: "add"
    property var editing: null
    property int step: 0
    property string connectionId: ""
    property var selected: []
    property string deviceKind: editing?.kind ?? "keyboard"
    property string deviceName: editing?.name ?? ""

    readonly property string backLabel: mode === "add" && step === 1 ? "Back to detected devices"
        : mode === "add" ? "Back to devices" : "Back to device details"
    readonly property var candidates: mode === "edit" ? [] : catalog.connections.filter(connection =>
        eligible(connection).length > 0 && (mode === "separate" || (connection.status === "connected"
            && (!pointingOnly || connection.suggested_kind !== "keyboard"))))
    readonly property var activeConnection: candidates.find(connection => connection.id === connectionId) ?? null
    readonly property bool validSelection: mode === "add"
        ? activeConnection !== null && eligible(activeConnection).length === selected.length
            && selected.every(source => eligible(activeConnection).some(item => sameSource(source, item)))
        : selected.length > 0 && selected.every(source =>
            candidates.some(connection => eligible(connection).some(item => sameSource(source, item))))
    readonly property bool canSave: !busy && deviceName.trim() !== ""
        && (mode === "edit" || validSelection && (mode === "separate" || step === 1))

    signal submitted(var request)
    signal cancelled()
    spacing: Theme.spacingM

    function transportName(connection) {
        const label = DeviceLabels.transport(connection.transport);
        return label ? I18n.trFor("wellbeingInsights", label) : "";
    }
    function eligible(connection) {
        return connection.interfaces.filter(item => mode === "separate" ? item.device === editing?.id : !item.device);
    }
    function sameSource(left, right) {
        return left.scope === right.scope && left.source === right.source;
    }
    function sourceFields(item) {
        return {scope: item.scope, source: item.source};
    }
    function choose(connection) {
        if (busy || !connection) return;
        if (mode === "separate") {
            for (const item of eligible(connection)) {
                if (!selected.some(source => sameSource(source, item)))
                    selected = [...selected, sourceFields(item)];
            }
            return;
        }
        const sources = eligible(connection).map(sourceFields);
        // Keep the draft on Back when the same connection is selected again.
        if (connectionId !== connection.id) {
            deviceName = connection.name;
            deviceKind = connection.suggested_kind;
        }
        connectionId = connection.id;
        selected = sources;
        step = 1;
        nameField.forceActiveFocus(Qt.TabFocusReason);
    }
    function toggle(item) {
        if (selected.some(source => sameSource(source, item)))
            selected = selected.filter(source => !sameSource(source, item));
        else selected = [...selected, sourceFields(item)];
    }
    function toggleConnection(connection) {
        const items = eligible(connection);
        if (items.every(item => selected.some(source => sameSource(source, item)))) {
            for (const item of items) toggle(item);
        } else {
            choose(connection);
        }
    }
    function focusCandidate(identifier) {
        for (let index = 0; index < addRows.count; ++index) {
            const row = addRows.itemAt(index);
            if (row?.modelData.id === identifier) {
                row.forceActiveFocus(Qt.BacktabFocusReason);
                return;
            }
        }
        addRows.itemAt(0)?.forceActiveFocus(Qt.TabFocusReason);
    }
    function goBack() {
        if (mode !== "add" || step !== 1) return false;
        step = 0;
        focusCandidate(connectionId);
        return true;
    }
    function save() {
        if (!canSave) return;
        const fields = {name: deviceName.trim(), kind: deviceKind};
        if (mode === "edit")
            submitted(Object.assign(fields, {operation: "device_update", device: editing.id}));
        else if (mode === "separate")
            submitted(Object.assign(fields, {operation: "device_separate", device: editing.id, sources: selected}));
        else
            submitted(Object.assign(fields, {operation: "device_add", connection: connectionId, sources: selected}));
    }
    function focusStart() {
        if (mode === "edit") nameField.forceActiveFocus(Qt.TabFocusReason);
        else if (mode === "separate") separationRows.itemAt(0)?.focusSelection();
        else focusCandidate("");
    }

    ActivityBackButton {
        visible: !root.externalBack
        destinationLabel: I18n.trFor("wellbeingInsights", root.backLabel)
        enabled: !root.busy
        onClicked: { if (!root.goBack()) root.cancelled(); }
    }
    StyledText {
        objectName: "digitalActivityDeviceSetupTitle"
        width: parent.width
        text: I18n.trFor("wellbeingInsights", root.mode === "edit" ? "Edit device"
            : root.mode === "separate" ? "Separate sources" : root.step === 0 ? "Add device" : "Confirm device")
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        wrapMode: Text.Wrap
    }

    Column {
        width: parent.width
        visible: root.mode === "add" && root.step === 0
        spacing: Theme.spacingS
        StyledText {
            width: parent.width
            visible: !root.candidates.length
            text: I18n.trFor("wellbeingInsights", root.loaded
                ? "No devices available to add." : "Loading devices…")
            color: Theme.surfaceVariantText
            wrapMode: Text.Wrap
        }
        Repeater {
            id: addRows
            model: root.mode === "add" ? root.candidates : []
            DeviceListRow {
                required property var modelData
                width: parent.width
                label: modelData.name
                subtitle: [I18n.trFor("wellbeingInsights", DeviceLabels.kind(modelData.suggested_kind)), root.transportName(modelData)].filter(Boolean).join(" · ")
                glyph: DeviceLabels.icon(modelData.suggested_kind)
                highlighted: root.connectionId === modelData.id
                Accessible.selected: highlighted
                enabled: !root.busy
                onClicked: root.choose(modelData)
            }
        }
    }

    Column {
        width: parent.width
        visible: root.mode === "separate"
        spacing: Theme.spacingS
        StyledText {
            width: parent.width
            text: I18n.trFor("wellbeingInsights", root.candidates.length
                ? "Activity history stays with the sources you move." : "No linked sources can be separated.")
            color: Theme.surfaceVariantText
            wrapMode: Text.Wrap
        }
        Repeater {
            id: separationRows
            model: root.mode === "separate" ? root.candidates : []
            DeviceDetectionCard {
                required property var modelData
                width: parent.width
                connection: modelData
                transportLabel: root.transportName(modelData)
                interfaceCountLabel: interfaces.length === 1 ? I18n.trFor("wellbeingInsights", "1 interface")
                    : I18n.trFor("wellbeingInsights", "%1 interfaces").arg(interfaces.length)
                interfaces: root.eligible(modelData)
                selection: root.selected
                busy: root.busy
                onConnectionToggled: root.toggleConnection(modelData)
                onInterfaceToggled: item => root.toggle(item)
            }
        }
    }

    ArchiveSection {
        compact: true
        width: parent.width
        visible: root.mode !== "add" || root.step === 1
        DTextField {
            id: nameField
            width: parent.width
            enabled: !root.busy
            labelText: I18n.trFor("wellbeingInsights", "Device name")
            controlHeight: Theme.buttonHeightS
            cornerRadius: Math.min(8, Theme.cornerRadius)
            maximumLength: 120
            text: root.deviceName
            onTextEdited: root.deviceName = text
        }
        StyledText {
            width: parent.width
            text: I18n.trFor("wellbeingInsights", "Device type")
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        DDropdown {
            width: parent.width
            enabled: !root.busy
            Accessible.name: I18n.trFor("wellbeingInsights", "Device type")
            options: optionValues.map(kind => I18n.trFor("wellbeingInsights", DeviceLabels.kind(kind)))
            optionValues: ["keyboard", "mouse", "touchpad"]
            currentValue: root.deviceKind
            onValueChanged: value => root.deviceKind = value
        }
    }

    StyledText {
        width: parent.width
        visible: (root.mode === "add" ? root.step === 1 : root.selected.length > 0) && !root.validSelection
        text: I18n.trFor("wellbeingInsights", root.mode === "add"
            ? "Device unavailable. Go back to select it again." : "The selected sources changed. Select the device again.")
        wrapMode: Text.Wrap
        color: Theme.error
    }
    DButton {
        anchors.right: parent.right
        maximumWidth: parent.width
        visible: root.mode !== "add" || root.step === 1
        enabled: root.canSave
        buttonHeight: Theme.buttonHeightXS
        variant: "filled"
        text: I18n.trFor("wellbeingInsights", root.mode === "edit" ? "Save"
            : root.mode === "separate" ? "Separate" : "Add device")
        onClicked: root.save()
    }
}
