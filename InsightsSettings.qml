// DMS settings adapter for shared archive controls; depends on the daemon and versioned UI.
import qs.Modules.Plugins
import "ui/v2_0_0_dev_11" as UI
PluginSettings {
    id: root
    pluginId: "wellbeingInsights"
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    UI.KeyboardSetup { width: parent.width; controller: root.controller }
    UI.DataControls { width: parent.width; controller: root.controller; selectionReport: root.controller?.results.window ?? root.controller?.todaySnapshot ?? null }
}
