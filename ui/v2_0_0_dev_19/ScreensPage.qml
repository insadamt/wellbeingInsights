// How long displays were used, which one, and where on it. The chart's measure also ranks the screens below it.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Measure.js" as Measure

MeasuredPage {
    id: root
    objectName: "digitalActivityScreens"
    operation: "screen_query"
    source: "screens"
    status: controller?.screenState ?? "unsupported"
    property string heatmapScreen: ""
    extraRequest: ({distribution: measure, heatmap_screen: heatmapScreen})
    readonly property var distribution: (report?.distribution ?? []).slice().sort((a, b) => (b.value ?? -1) - (a.value ?? -1))
    readonly property real distributed: Math.max(1e-9, distribution.reduce((sum, row) => sum + (row.value ?? 0), 0))
    lead: "active"
    beside: ["on", "focused", "clicks", "focus_switches"]
    measures: [
        {id: "active", label: "Active use", unit: "time", note: "Time with keyboard, mouse or touchpad input on a screen."},
        {id: "on", label: "Screen on", unit: "time", note: "Added up over all screens."},
        {id: "focused", label: "Focused", unit: "time", note: "Time a screen held the focused window."},
        {id: "clicks", label: "Located clicks", note: "Clicks whose place on a screen is known. Mouse & touchpad counts every click."},
        {id: "focus_switches", label: "Focus switches"},
        {id: "connected", label: "Connected", unit: "time"},
        {id: "cursor", label: "Cursor moving", unit: "time"},
        {id: "cursor_switches", label: "Cursor crossed screens"},
        {id: "pixels", label: "Cursor travel", unit: "px"},
        {id: "metres", label: "Cursor travel on the panel", unit: "m", note: "Estimated from the panel's physical size."}
    ]
    onDeviceIdChanged: heatmapScreen = ""
    filters: Component {
        FilterMenu {
            menuName: "screen_queryDevice"
            label: root.tr("Screen")
            visible: options.length > 2
            options: [{value: "", label: root.tr("All screens")}].concat((root.report?.devices ?? []).map(device => ({value: device.id, label: device.name})))
            value: root.deviceId
            onChosen: value => root.deviceId = value
        }
    }
    details: Component {
        Column {
            spacing: Theme.spacingXL
            Column {
                objectName: "digitalActivityScreenDistribution"
                width: parent.width
                spacing: Theme.spacingS
                visible: root.distribution.length > 1
                SectionTitle { width: parent.width; title: root.tr("%1 by screen").arg(root.tr(root.charting.label)) }
                RankList {
                    width: parent.width
                    rows: root.distribution.map(row => ({id: row.id, label: ((root.report?.screens ?? []).find(screen => screen.id === row.id)?.label ?? row.name) + (row.connector ? " · " + row.connector : ""), icon: "monitor", value: Measure.format(row.value, root.charting.unit), share: (row.value ?? 0) / root.distributed}))
                }
            }
            ScreenHeatmap {
                width: parent.width
                screens: root.report?.screens ?? []
                screenId: root.report?.heatmap_screen ?? ""
                grid: root.report?.grid ?? ({})
                onScreenRequested: id => root.heatmapScreen = id
            }
        }
    }
}
