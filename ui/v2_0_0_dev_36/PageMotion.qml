// Short entry of a page: it rises from the side it was chosen from. Instant when reduced motion is on.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon

Item {
    id: root
    objectName: "wellbeingPageMotion"
    required property Item target
    property bool shown: false
    // 1 enters from below or after, -1 from above or before.
    property int direction: 1
    property real distance: Theme.spacingM
    property real offset: 0
    readonly property bool animate: shown && !DCommon.Style.reduceMotion
    function settle() { reveal.stop(); target.opacity = 1; offset = 0; }
    function enter() {
        settle();
        if (animate) reveal.restart();
    }
    onShownChanged: if (shown) enter(); else settle()
    onAnimateChanged: if (!animate) settle()
    Component.onCompleted: enter()
    ParallelAnimation {
        id: reveal
        NumberAnimation { target: root.target; property: "opacity"; from: 0.25; to: 1; duration: Theme.shortDuration; easing.type: Easing.OutCubic }
        Settle { target: root; property: "offset"; from: root.direction * root.distance; to: 0 }
    }
}
