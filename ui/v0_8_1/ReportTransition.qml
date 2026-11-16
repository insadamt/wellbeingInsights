// Fade-through data swaps keep previous values until a matching result arrives; respects hidden and reduced-motion states.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon

Item {
    id: root
    property var incoming: null
    property var displayed: null
    property bool live: false
    property bool immediate: false
    property real contentOpacity: 1
    readonly property int motionDuration: live && !DCommon.Style.reduceMotion ? Theme.shortDuration * 2 : 0
    onIncomingChanged: {
        if (immediate || !incoming || !displayed || incoming.app_id !== displayed.app_id || motionDuration === 0) {
            change.stop(); displayed = incoming; contentOpacity = 1;
        } else change.restart();
    }
    onLiveChanged: if (!live) { change.stop(); displayed = incoming; contentOpacity = 1; }
    onMotionDurationChanged: if (motionDuration === 0) { change.stop(); displayed = incoming; contentOpacity = 1; }
    SequentialAnimation {
        id: change
        NumberAnimation { target: root; property: "contentOpacity"; to: 0; duration: root.motionDuration / 2 }
        ScriptAction { script: root.displayed = root.incoming }
        NumberAnimation { target: root; property: "contentOpacity"; to: 1; duration: root.motionDuration / 2 }
    }
}
