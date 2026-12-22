// Keeps the focus in sight: when Tab or an arrow key moves it out of the visible part, the scrolling area around it
// follows. A click never scrolls, because the page must not move under the pointer. Depends on DMS's revealRange().
import QtQuick

Item {
    id: root
    visible: false
    // Focus outside this item is somebody else's.
    required property Item scope
    readonly property var window: scope.Window.window
    function follow() {
        const focused = window?.activeFocusItem ?? null;
        if (!focused || focused.visualFocus === false) return;
        let area = null, inside = false;
        for (let above = focused; above && !inside; above = above.parent) {
            if (area === null && above !== focused && typeof above.revealRange === "function") area = above;
            inside = above === scope;
        }
        if (!inside || area === null) return;
        const top = focused.mapToItem(area.contentItem, 0, 0).y;
        area.revealRange(top, top + focused.height);
    }
    Connections {
        target: root.window
        // An item learns whether a key or a click brought the focus only after the window announces it.
        function onActiveFocusItemChanged() { Qt.callLater(root.follow); }
    }
}
