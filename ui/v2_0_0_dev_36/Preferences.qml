// The plugin's own settings: read and saved through DMS, and carried along by a backup together with the arrangement of the
// dashboard tiles, which DMS keeps among its settings. A pause is not carried, so a restore never stops a recording.
// Depends on the plugin service and on DMS's settings.
import QtQuick
import qs.Common
import "Comparison.js" as Comparison

QtObject {
    id: root
    required property var controller
    // What the dashboard counts: "screen_time", "openings" or "switches".
    property string metric: "screen_time"
    property bool tracksDevices: true
    // Seconds between two saves of device counts.
    property int interval: 60
    property var excludedKeyboards: []
    // How every change badge reads: "percent" or "multiple". Kept only in DMS's store, where the badges read it themselves.
    readonly property string changeStyle: SettingsData.getPluginSetting(controller.pluginId, "changeStyle", "percent")
    // What a period that still runs is compared with: "point", the same stretch of the one before, or "whole", all of it.
    readonly property string compareWith: SettingsData.getPluginSetting(controller.pluginId, "compareWith", "point") === "whole" ? "whole" : "point"
    readonly property var metrics: ["screen_time", "openings", "switches"]
    // DMS files the tiles of a plugin's dashboard tab under this name.
    readonly property string tab: "plugin_" + controller.pluginId

    function fits(seconds) { return Number.isInteger(seconds) && seconds >= 1 && seconds <= 3600; }
    // The service is read when it is needed: loading happens while it is being set, before a binding to it has followed.
    function save(key, value) { controller.pluginService?.savePluginData?.(controller.pluginId, key, value); }
    function load() {
        const saved = (key, fallback) => controller.pluginService?.loadPluginData?.(controller.pluginId, key, fallback) ?? fallback;
        metric = metrics.includes(saved("metric", "")) ? saved("metric", "") : "screen_time";
        tracksDevices = saved("keyboardTracking", true) !== false;
        interval = fits(Number(saved("keyboardInterval", 60))) ? Number(saved("keyboardInterval", 60)) : 60;
        const excluded = saved("excludedKeyboardDevices", []);
        excludedKeyboards = Array.isArray(excluded) ? excluded : [];
    }

    function setMetric(value) { if (value !== metric && metrics.includes(value)) { metric = value; save("metric", value); } }
    function setTracksDevices(value) { tracksDevices = value; save("keyboardTracking", value); }
    function setInterval(value) { if (fits(value)) { interval = value; save("keyboardInterval", value); } }
    function setChangeStyle(value) { if (Comparison.CHANGE_STYLES.includes(value)) save("changeStyle", value); }
    function setCompareWith(value) { if (Comparison.COMPARED_WITH.includes(value)) save("compareWith", value); }
    // True when the list grew.
    function exclude(devices) {
        const additions = Array.isArray(devices) ? devices.filter(id => typeof id === "string" && /^[a-f0-9]{64}$/.test(id) && !excludedKeyboards.includes(id)) : [];
        if (!additions.length) return false;
        excludedKeyboards = excludedKeyboards.concat(additions);
        save("excludedKeyboardDevices", excludedKeyboards);
        return true;
    }

    // ===== With a backup =====
    function carried() {
        const tiles = SettingsData.dashOptions?.[tab];
        return Object.assign({metric: metric, interval: interval, changes: changeStyle, compare: compareWith}, tiles ? {tiles: tiles} : {});
    }
    // The helper has dropped what makes no sense, and the tile grid ignores tiles it does not know.
    function adopt(settings) {
        if (settings.metric) setMetric(settings.metric);
        if (settings.interval) setInterval(settings.interval);
        if (settings.changes) setChangeStyle(settings.changes);
        if (settings.compare) setCompareWith(settings.compare);
        if (settings.tiles) SettingsData.set("dashOptions", Object.assign({}, SettingsData.dashOptions, {[tab]: settings.tiles}));
    }
}
