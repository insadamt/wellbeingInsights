// On-demand window around the app shell. It adds only what belongs to a window: its size, its buttons and dragging;
// opening it starts on today's overview, or on the app or page that was asked for.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets
import qs.Widgets

DFloatingWindow {
    id: root
    property string pluginId: "wellbeingInsights"
    property var pluginService: null
    title: I18n.trFor(pluginId, "Digital Activity")
    readonly property real minimumExtent: Theme.fontSizeMedium * 30
    function widthWithin(preferred) {
        const available = (screen?.width ?? 0) - 2 * Theme.spacingL;
        return available > 0 ? Math.min(preferred, available) : preferred;
    }
    minimumSize: Qt.size(widthWithin(minimumExtent), heightWithin(minimumExtent, 2 * Theme.spacingL))
    implicitWidth: widthWithin(Theme.fontSizeMedium * 78)
    implicitHeight: heightWithin(Theme.fontSizeMedium * 57, 2 * Theme.spacingL)
    visible: false
    property bool openedOnce: false
    signal releaseRequested()
    onVisibleChanged: if (!visible && openedOnce) releaseRequested()
    onClosed: visible = false

    function showWindow(appId, page) {
        view.beginOpening();
        openedOnce = true;
        minimized = false;
        visible = true;
        if (appId) view.openApp(appId);
        else if (page) view.navigate(page);
        const backing = content.Window.window;
        if (backing && typeof backing.requestActivate === "function") backing.requestActivate();
    }

    Item {
        id: content
        anchors.fill: parent
        // Lies under the shell's own header, so its empty parts drag the window and its text stays selectable by none.
        DWindowHeader {
            id: titleBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: view.headerHeight
            controls: windowControls
            onCloseRequested: root.visible = false
        }
        InsightsView {
            id: view
            anchors.fill: parent
            pluginId: root.pluginId
            pluginService: root.pluginService
            windowControlsWidth: titleBar.compositorDecorated ? 0 : titleBar.buttonsReserve
            live: root.visible && !root.minimized
        }
        FloatingWindowControls { id: windowControls; targetWindow: root }
    }
}
