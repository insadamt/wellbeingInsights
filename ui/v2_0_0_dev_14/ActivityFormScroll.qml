// Vertically scrolls device and settings forms, keeping native keyboard focus inside the visible viewport.
import QtQuick
import qs.DCommon.Widgets

DFlickable {
    id: root
    contentWidth: width
    clip: true

    Connections {
        target: root.Window.window
        enabled: root.visible
        function onActiveFocusItemChanged() {
            const focused = root.Window.window?.activeFocusItem;
            let ancestor = focused;
            while (ancestor && ancestor !== root.contentItem) ancestor = ancestor.parent;
            if (ancestor && focused.visible) {
                const top = focused.mapToItem(root.contentItem, 0, 0).y;
                root.revealRange(top, top + focused.height);
            }
        }
    }
}
