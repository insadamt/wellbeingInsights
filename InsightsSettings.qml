// DMS settings entry of the plugin; shows the app's own settings panel. Depends on the daemon and the versioned UI.
import qs.Modules.Plugins
import qs.Services
import "ui/v2_0_0_dev_38" as UI

PluginSettings {
    id: root
    pluginId: "wellbeingInsights"
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    UI.SettingsPanel { width: parent.width; controller: root.controller; showsShortcuts: false; onWellbeingSettingsRequested: PopoutService.openSettingsWithTab("wellbeing") }
}
