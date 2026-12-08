// Presents saved mouse and touchpad reports with independent per-hardware DPI settings.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

PeripheralReport {
    id: root
    objectName: "digitalActivityPointing"
    operation: "pointing_query"
    title: tr("Pointing Devices")
    allDevices: tr("All pointing devices")
    metric: "clicks"
    groupedSummary: true
    property string deviceKind: ""
    deviceOptions: devices.filter(device => !deviceKind || device.kind === deviceKind)
    readonly property var visibleDevices: deviceOptions.filter(device => !deviceId || device.id === deviceId)
    readonly property string status: controller?.pointingState ?? "unavailable"
    readonly property var statusLabels: ({
        update_required: "Update the device collector for pointing statistics",
        setup_required: "Set up the device collector to track pointing activity",
        no_reader: "No saved pointing device is collecting",
        archive_error: "Pointing activity could not be saved",
        suspended: "Pointing collection is suspended",
        disabled: "Device tracking is paused",
        permission_denied: "Device collector access denied",
        unavailable: "Pointing collector unavailable",
        incompatible: "Device collector update required"
    })
    message: statusLabels[status] ? tr(statusLabels[status]) : ""
    queryOptions: ({device_kind: deviceKind})
    onDeviceIdChanged: if (deviceId) deviceKind = ""

    summary: [
        {id: "clicks", label: "Clicks", icon: "ads_click"},
        {id: "distance", label: "Estimated distance", unit: "m", icon: "straighten"},
        {id: "active", label: "Active time", unit: "time", icon: "schedule"},
        {id: "sessions", label: "Sessions", icon: "timeline"},
        {id: "doubles", label: "Est. double clicks", icon: "touch_app"},
        {id: "click_rate", label: "Clicks / active min", unit: "rate", icon: "speed"},
        {id: "average_session", label: "Average session", unit: "time", icon: "avg_time"},
        {id: "longest_session", label: "Longest session", unit: "time", icon: "timer"}
    ]

    chartMetrics: [summary[0], summary[4], summary[1], summary[2],
        {id: "counts", label: "Mouse sensor counts"},
        {id: "scroll", label: "Scroll steps", unit: "steps"},
        {id: "up", label: "Scroll up", unit: "steps"},
        {id: "down", label: "Scroll down", unit: "steps"},
        {id: "left", label: "Scroll left", unit: "steps"},
        {id: "right", label: "Scroll right", unit: "steps"}
    ]

    selector: Component {
        DDropdown {
            objectName: "digitalActivityPointingType"
            width: 145
            dropdownWidth: width
            text: ""
            emptyText: root.tr("All types")
            focusPolicy: Qt.StrongFocus
            options: [root.tr("All types"), root.tr("Mice"), root.tr("Touchpads")]
            optionValues: ["", "mouse", "touchpad"]
            currentValue: root.deviceKind
            enabled: root.deviceId === ""
            onValueChanged: value => root.deviceKind = value
        }
    }

    details: Component {
        PointingDetails {
            controller: root.controller
            report: root.report
            period: root.selection.kind
            showsMouse: root.visibleDevices.some(device => device.kind === "mouse")
            showsTouchpad: root.visibleDevices.some(device => device.kind === "touchpad")
        }
    }
}
