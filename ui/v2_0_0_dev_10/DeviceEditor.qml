// Confirms discovered interfaces and their device assignment using native DMS form controls.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    objectName: "digitalActivityDeviceEditor"
    required property var catalog
    property bool busy: false
    property string mode: "add"
    property var editing: null
    property var selected: []
    property string target: ""
    property string connectionMode: ""
    property string deviceKind: editing?.kind ?? "keyboard"
    property string deviceName: editing?.name ?? ""
    signal submitted(var request)
    signal cancelled()
    spacing: Theme.spacingS

    function contains(item) {
        return selected.some(source => source.scope === item.scope && source.source === item.source);
    }
    function toggle(item) {
        selected = contains(item) ? selected.filter(source => source.scope !== item.scope || source.source !== item.source)
            : [...selected, {scope: item.scope, source: item.source}];
    }
    function choose(connection) {
        for (const item of connection.interfaces) if (!contains(item)) toggle(item);
        if (!editing && !deviceName) {
            deviceName = connection.name;
            deviceKind = connection.suggested_kind;
        }
    }
    function save() {
        const fields = {sources: selected, name: deviceName, kind: deviceKind, connection_mode: connectionMode};
        if (mode === "edit") submitted(Object.assign(fields, {operation: "device_update", device: editing.id}));
        else if (mode === "separate") submitted(Object.assign(fields, {operation: "device_separate", device: editing.id}));
        else if (target) submitted(Object.assign(fields, {operation: "device_assign", device: target}));
        else submitted(Object.assign(fields, {operation: "device_add"}));
    }

    DButton { text: I18n.trFor("wellbeingInsights", "Back"); iconName: "arrow_back"; enabled: !root.busy; onClicked: root.cancelled() }
    StyledText {
        width: parent.width
        text: root.mode === "edit" ? I18n.trFor("wellbeingInsights", "Edit device")
            : root.mode === "separate" ? I18n.trFor("wellbeingInsights", "Separate connections")
            : I18n.trFor("wellbeingInsights", "Add device")
        font.pixelSize: Theme.fontSizeLarge
    }
    Repeater {
        model: root.mode === "edit" ? [] : root.catalog.connections.filter(connection =>
            root.mode !== "separate" || connection.interfaces.some(item => item.device === root.editing.id))
        DCard {
            id: connectionCard
            required property var modelData
            property bool expanded: false
            width: parent.width
            implicitHeight: connectionBody.implicitHeight + pad * 2
            Column {
                id: connectionBody
                width: parent.width
                spacing: Theme.spacingS
                DButton {
                    width: parent.width
                    text: connectionCard.modelData.name
                    iconName: "add"
                    enabled: !root.busy
                    onClicked: root.choose(Object.assign({}, connectionCard.modelData,
                        {interfaces: connectionCard.modelData.interfaces.filter(item => root.mode !== "separate" || item.device === root.editing.id)}))
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: connectionCard.modelData.transport + " · " + connectionCard.modelData.status
                        + " · " + connectionCard.modelData.suggested_kind
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    visible: connectionCard.modelData.interfaces.some(item => item.device !== "")
                    text: root.catalog.devices.filter(device => connectionCard.modelData.interfaces.some(item => item.device === device.id)).map(device => device.name).join(", ")
                }
                DButton {
                    visible: root.catalog.connections.filter(item => item.parent === connectionCard.modelData.parent).length > 1 && root.mode === "add"
                    text: I18n.trFor("wellbeingInsights", "Select related interfaces")
                    enabled: !root.busy
                    variant: "text"
                    onClicked: {
                        for (const connection of root.catalog.connections.filter(item => item.parent === connectionCard.modelData.parent))
                            root.choose(connection);
                    }
                }
                DButton {
                    text: I18n.trFor("wellbeingInsights", "Interfaces")
                    variant: "text"
                    iconName: connectionCard.expanded ? "expand_less" : "expand_more"
                    onClicked: connectionCard.expanded = !connectionCard.expanded
                }
                Column {
                    width: parent.width
                    visible: connectionCard.expanded
                    Repeater {
                        model: connectionCard.modelData.interfaces.filter(item => root.mode !== "separate" || item.device === root.editing.id)
                        DButton {
                            required property var modelData
                            width: parent.width
                            enabled: !root.busy
                            iconName: root.contains(modelData) ? "check_box" : "check_box_outline_blank"
                            text: modelData.name + " · " + modelData.kind
                                + (modelData.device ? " · " + (root.catalog.devices.find(device => device.id === modelData.device)?.name ?? "") : "")
                            onClicked: root.toggle(modelData)
                        }
                    }
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    visible: connectionCard.modelData.suggestions.length > 0
                    text: I18n.trFor("wellbeingInsights", "Suggested match") + " · "
                        + root.catalog.devices.filter(device => connectionCard.modelData.suggestions.includes(device.id)).map(device => device.name).join(", ")
                }
            }
        }
    }
    StyledText {
        visible: root.mode !== "edit"
        text: I18n.trFor("wellbeingInsights", "%1 interfaces selected").arg(root.selected.length)
    }
    DDropdown {
        visible: root.mode === "add"
        width: parent.width
        options: [I18n.trFor("wellbeingInsights", "Add as new device"), ...root.catalog.devices.map(device => I18n.trFor("wellbeingInsights", "Merge with %1").arg(device.name))]
        optionValues: ["", ...root.catalog.devices.map(device => device.id)]
        currentValue: root.target
        onValueChanged: value => root.target = value
    }
    DDropdown {
        width: parent.width
        visible: root.mode === "add"
        options: [I18n.trFor("wellbeingInsights", "Detected connection type"), I18n.trFor("wellbeingInsights", "USB cable"), I18n.trFor("wellbeingInsights", "2.4 GHz dongle")]
        optionValues: ["", "usb", "dongle"]
        currentValue: root.connectionMode
        onValueChanged: value => root.connectionMode = value
    }
    DTextField {
        width: parent.width
        visible: root.target === ""
        labelText: I18n.trFor("wellbeingInsights", "Device name")
        maximumLength: 120
        text: root.deviceName
        onTextEdited: root.deviceName = text
    }
    DDropdown {
        width: parent.width
        visible: root.target === ""
        options: [I18n.trFor("wellbeingInsights", "Keyboard"), I18n.trFor("wellbeingInsights", "Mouse"), I18n.trFor("wellbeingInsights", "Touchpad")]
        optionValues: ["keyboard", "mouse", "touchpad"]
        currentValue: root.deviceKind
        onValueChanged: value => root.deviceKind = value
    }
    DButton {
        text: root.mode === "edit" ? I18n.trFor("wellbeingInsights", "Save")
            : root.mode === "separate" ? I18n.trFor("wellbeingInsights", "Separate")
            : root.target ? I18n.trFor("wellbeingInsights", "Merge") : I18n.trFor("wellbeingInsights", "Add")
        enabled: !root.busy && (root.mode === "edit" || root.selected.length > 0) && (root.target !== "" || root.deviceName.trim() !== "")
        onClicked: root.save()
    }
}
