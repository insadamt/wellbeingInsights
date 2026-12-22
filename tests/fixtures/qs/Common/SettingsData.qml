// Minimal settings contract for the isolated daemon integration test.
pragma Singleton
import QtQuick
QtObject {
    property int firstDayOfWeek: 1
    function getPluginSetting(pluginId, key, fallback) { return fallback; }
}
