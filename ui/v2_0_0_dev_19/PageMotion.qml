// Short directional entry motion for persistent pages; depends on DMS reduced-motion preferences and an owner-bound translation.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon

Item {
    id: root
    objectName: "wellbeingPageMotion"
    required property Item target
    property bool shown: false
    property bool automatic: true
    property int direction: 1
    property real offset: 0
    readonly property bool animate: shown && !DCommon.Style.reduceMotion
    function settle() { reveal.stop(); target.opacity = 1; offset = 0; }
    function enter() {
        settle();
        if (animate) reveal.restart();
    }
    onShownChanged: if (shown && automatic) enter(); else settle()
    onAnimateChanged: if (!animate) settle()
    Component.onCompleted: if (automatic) enter()
    ParallelAnimation {
        id: reveal
        NumberAnimation { target: root.target; property: "opacity"; from: 0.84; to: 1; duration: Theme.mediumDuration; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "offset"; from: root.direction * Theme.spacingM; to: 0; duration: Theme.mediumDuration; easing.type: Easing.OutCubic }
    }
}
