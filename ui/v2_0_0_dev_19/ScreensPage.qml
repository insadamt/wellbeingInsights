// Presents compositor-derived screen usage and per-panel heatmaps independently of pointing input.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

PeripheralReport {
    id: root
    objectName: "digitalActivityScreens"
    operation: "screen_query"
    title: tr("Screens")
    titleIcon: "monitor"
    groupedSummary: true
    summaryTitle: tr("Screen activity")
    allDevices: tr("All screens")
    metric: "active"
    readonly property string status: controller?.screenState ?? "unsupported"
    property string distributionMetric: "active"
    property string heatmapScreen: ""
    readonly property var statusLabels: ({
        disabled: "Device tracking is paused",
        unavailable: "Screen provider unavailable",
        unsupported: "Screen tracking requires Hyprland",
        archive_error: "Screen activity could not be saved"
    })
    message: statusLabels[status] ? tr(statusLabels[status]) : ""
    queryOptions: ({distribution: distributionMetric, heatmap_screen: heatmapScreen})
    onDeviceIdChanged: heatmapScreen = ""

    summary: [
        {id: "active", label: "Active usage", unit: "time", icon: "timer"},
        {id: "connected", label: "Connected time", unit: "time", icon: "cable"},
        {id: "on", label: "Screen-on time", unit: "time", icon: "light_mode"},
        {id: "focused", label: "Focused time", unit: "time", icon: "center_focus_strong"},
        {id: "cursor", label: "Active cursor time", unit: "time", icon: "ads_click"},
        {id: "pixels", label: "Virtual cursor distance", unit: "px", icon: "moving"},
        {id: "metres", label: "Estimated panel distance", unit: "m", icon: "straighten"},
        {id: "clicks", label: "Localized clicks", icon: "touch_app"},
        {id: "cursor_switches", label: "Cursor switches", icon: "swap_horiz"},
        {id: "focus_switches", label: "Focus switches", icon: "flip_to_front"}
    ]

    setup: Component { ScreenProviderSetup { state: root.status; controller: root.controller } }

    details: Component {
        Column {
            spacing: Theme.spacingM
            ScreenDistribution {
                width: parent.width
                rows: root.report?.distribution ?? []
                metrics: root.summary
                selected: root.distributionMetric
                formatValue: value => root.format(value, root.summary.find(item => item.id === root.distributionMetric)?.unit)
                onMetricRequested: id => root.distributionMetric = id
            }
            ScreenHeatmap {
                width: parent.width
                screens: root.report?.screens ?? []
                screenId: root.report?.heatmap_screen ?? ""
                gridValues: root.report?.grid ?? ({})
                onScreenRequested: id => root.heatmapScreen = id
                formatValue: (value, unit) => root.format(value, unit)
            }
            ScreenSpecifications {
                width: parent.width
                screens: (root.report?.screens ?? []).filter(screen => screen.id !== root.report?.heatmap_screen)
            }
        }
    }
}
