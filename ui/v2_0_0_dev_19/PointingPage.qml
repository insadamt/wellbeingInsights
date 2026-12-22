// Clicks, distance and scrolling of mice and touchpads. One filter covers all devices, one kind, or one device;
// mouse DPI, which turns counts into distance, is set in a side sheet.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

MeasuredPage {
    id: root
    objectName: "digitalActivityPointing"
    operation: "pointing_query"
    source: "pointing"
    status: controller?.pointingState ?? "unavailable"
    property string deviceKind: ""
    extraRequest: ({device_kind: deviceKind})
    readonly property var devices: report?.devices ?? []
    readonly property var shown: devices.filter(device => (!deviceId || device.id === deviceId) && (!deviceKind || device.kind === deviceKind))
    readonly property var mice: report?.settings ?? []
    lead: "clicks"
    beside: ["distance", "active", "scroll", "sessions"]
    charted: ["clicks", "distance", "active", "scroll", "doubles", "up", "down", "left", "right"]
    measures: [
        {id: "clicks", label: "Clicks"},
        {id: "distance", label: "Distance", unit: "m", note: report?.distance_partial ? "Some devices do not report distance." : ""},
        {id: "active", label: "Active time", unit: "time"},
        {id: "scroll", label: "Scroll steps"},
        {id: "sessions", label: "Sessions"},
        {id: "doubles", label: "Double clicks", note: "Estimated from the time between two clicks."},
        {id: "click_rate", label: "Clicks per active minute", unit: "rate"},
        {id: "average_session", label: "Average session", unit: "time"},
        {id: "longest_session", label: "Longest session", unit: "time"},
        {id: "up", label: "Scroll up", hidden: true}, {id: "down", label: "Scroll down", hidden: true},
        {id: "left", label: "Scroll left", hidden: true}, {id: "right", label: "Scroll right", hidden: true}
    ]
    onDeviceIdChanged: if (deviceId) deviceKind = ""

    filters: Component {
        FilterMenu {
            menuName: "pointing_queryDevice"
            label: root.tr("Device")
            options: [{value: "", label: root.tr("All devices"), icon: "devices_other"}]
                .concat(["mouse", "touchpad"].filter(kind => root.devices.filter(device => device.kind === kind).length > 0 && new Set(root.devices.map(device => device.kind)).size > 1)
                    .map(kind => ({value: "kind:" + kind, label: root.tr(kind === "mouse" ? "Mice" : "Touchpads"), icon: Labels.icon(kind)})))
                .concat(root.devices.map(device => ({value: device.id, label: device.name, icon: Labels.icon(device.kind)})))
            value: root.deviceId || (root.deviceKind ? "kind:" + root.deviceKind : "")
            onChosen: value => {
                root.deviceId = value.startsWith("kind:") ? "" : value;
                root.deviceKind = value.startsWith("kind:") ? value.slice(5) : "";
            }
        }
    }
    actions: mice.length > 0 ? dpiAction : null
    Component {
        id: dpiAction
        DButton {
            objectName: "digitalActivityDpiButton"
            variant: "text"
            textColor: Theme.surfaceText
            buttonHeight: Theme.buttonHeightXS
            iconName: "tune"
            iconSize: Theme.iconSizeSmall + 2
            text: root.tr("Mouse DPI")
            onClicked: dpiSheet.open()
        }
    }
    details: Component {
        PointingDetails {
            report: root.report
            fair: root.fair
            touchpadOnly: root.shown.length > 0 && root.shown.every(device => device.kind === "touchpad")
            showsTouchpad: root.shown.some(device => device.kind === "touchpad")
        }
    }
    MouseDpi { id: dpiSheet; controller: root.controller; mice: root.mice }
}
