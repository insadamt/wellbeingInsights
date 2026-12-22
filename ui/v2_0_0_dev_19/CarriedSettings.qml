// The settings that travel with a backup: the dashboard's measure, how often device counts are saved, and the
// arrangement of the dashboard tiles, which DMS keeps among its own settings. A pause does not travel, so a restore
// never stops a recording. Depends on the daemon and on DMS's settings.
import QtQuick
import qs.Common

QtObject {
    id: root
    required property var controller
    // DMS files the tiles of a plugin's dashboard tab under this name.
    readonly property string tab: "plugin_" + controller.pluginId

    function read() {
        const settings = {metric: controller.metric, interval: controller.keyboardInterval};
        const tiles = SettingsData.dashOptions?.[tab];
        if (tiles) settings.tiles = tiles;
        return settings;
    }
    // The helper has dropped what makes no sense, and the tile grid ignores tiles it does not know.
    function apply(settings) {
        if (settings.metric) controller.selectMetric(settings.metric);
        if (settings.interval) controller.setKeyboardInterval(settings.interval);
        if (settings.tiles) SettingsData.set("dashOptions", Object.assign({}, SettingsData.dashOptions, {[tab]: settings.tiles}));
    }
}
