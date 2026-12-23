// Room for a column of changes, in text sizes: the usual width, and more where a figure is longer, so a change that is
// written out in full never runs into the value beside it. Depends on Comparison.js and the style chosen in the settings.
import QtQuick
import qs.Common
import "Comparison.js" as Comparison

QtObject {
    readonly property string style: SettingsData.getPluginSetting("wellbeingInsights", "changeStyle", "percent")
    function of(deltas, least) {
        return Math.max(least ?? Comparison.CHANGE_ROOM, ...deltas.map(delta => Comparison.changeSize(delta, Qt.locale(), style).length * 0.6 + 1.1));
    }
}
