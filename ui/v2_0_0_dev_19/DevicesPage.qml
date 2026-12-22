// Saved keyboards, mice, touchpads and screens. A row opens the device's sheet; its chart icon opens its activity.
// New hardware is announced on the Add button. Depends on device_catalog.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels
import "Status.js" as Status

Page {
    id: root
    objectName: "digitalActivityManageDevices"
    usesPeriod: false
    signal activityRequested(var device)
    property string search: ""
    property var searchField: null
    readonly property var catalog: query.report ?? ({devices: [], detections: []})
    readonly property var shown: catalog.devices.filter(device => Labels.matches(device, search, text => root.tr(text)))
    readonly property var groups: [{kind: "keyboard", label: "Keyboards"}, {kind: "mouse", label: "Mice"}, {kind: "touchpad", label: "Touchpads"}, {kind: "screen", label: "Screens"}]
        .map(group => ({label: group.label, devices: shown.filter(device => device.kind === group.kind)})).filter(group => group.devices.length > 0)
    readonly property string status: controller?.keyboardState ?? "unavailable"
    function tr(text) { return I18n.trFor(pluginId, text); }
    function focusSearch() { searchField?.focusSearch(); return true; }
    function resetForOpening() { searchField?.clear(); sheet.close(); scroll.contentY = 0; }

    actions: Component {
        DButton {
            objectName: "digitalActivityAddDevice"
            // Stands out only while new hardware waits.
            variant: root.catalog.detections.length > 0 ? "filled" : "text"
            textColor: root.catalog.detections.length > 0 ? Theme.onPrimary : Theme.surfaceText
            buttonHeight: Theme.buttonHeightXS
            iconName: "add"
            iconSize: Theme.iconSizeSmall + 2
            text: root.catalog.detections.length > 0 ? root.tr("Add device (%1 new)").arg(root.catalog.detections.length) : root.tr("Add device")
            onClicked: sheet.openAdd()
        }
    }
    filters: catalog.devices.length > 6 ? searchFilter : null
    Component { id: searchFilter; SearchBox { id: field; objectName: "digitalActivityDeviceSearch"; placeholder: root.tr("Search devices"); Component.onCompleted: root.searchField = field; onTextChanged: root.search = text } }
    ReportQuery { id: query; controller: root.controller; live: root.live; key: "allDevices"; pace: 2000; request: ({operation: "device_catalog"}) }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onDevicesChanged() { query.refresh(); }
        function onDeviceSessionChanged() { query.refresh(); }
        function onArchiveChanged() { query.refresh(); }
    }
    DeviceSheet { id: sheet; controller: root.controller; catalog: root.catalog; onSaved: query.ask() }

    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight + Theme.spacingL
        Column {
            id: body
            x: Theme.spacingM
            width: scroll.width - Theme.spacingM * 2
            spacing: Theme.spacingL
            Notice {
                width: parent.width
                text: root.status === "tracking" || root.status === "no_keyboard" ? "" : root.tr(Status.message("keyboard", root.status))
                fault: Status.isFault(root.status)
                actionText: Status.isFault(root.status) ? root.tr("Settings") : ""
                onActivated: root.pageRequested("settings")
            }
            EmptyState {
                objectName: "digitalActivityNoDevices"
                width: parent.width
                visible: query.report !== null && root.shown.length === 0
                iconName: root.search ? "search_off" : "devices_other"
                text: root.search ? root.tr("No device matches “%1”").arg(root.search) : root.tr("No saved devices. Add one to start recording it.")
                actionText: root.search ? root.tr("Clear search") : root.tr("Add device")
                onActivated: root.search ? root.searchField.clear() : sheet.openAdd()
            }
            Repeater {
                model: root.groups
                Column {
                    id: group
                    required property var modelData
                    objectName: "digitalActivityDeviceSection"
                    width: body.width
                    SectionTitle { width: parent.width; title: root.tr(group.modelData.label); count: String(group.modelData.devices.length) }
                    Repeater {
                        model: group.modelData.devices
                        DeviceRow {
                            required property var modelData
                            required property int index
                            objectName: "digitalActivitySavedDevice"
                            width: group.width
                            device: modelData
                            last: index === group.modelData.devices.length - 1
                            onClicked: sheet.openDevice(modelData.id)
                            onActivityRequested: root.activityRequested(modelData)
                        }
                    }
                }
            }
        }
    }
}
