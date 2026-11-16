// Short destination/detail reveal without hidden animation work; depends on DMS motion preferences.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon

Item {
    id: root
    required property Item target
    property bool shown: false
    readonly property bool animate: shown && !DCommon.Style.reduceMotion
    onAnimateChanged: if (!animate) { reveal.stop(); target.opacity = 1; }
    Component.onCompleted: if (animate) reveal.restart()
    onShownChanged: {
        reveal.stop();
        if (animate) reveal.restart();
        else target.opacity = 1;
    }
    NumberAnimation {
        id: reveal
        target: root.target
        property: "opacity"
        from: 0
        to: 1
        duration: Theme.shortDuration * 2
        easing.type: Easing.OutCubic
    }
}
