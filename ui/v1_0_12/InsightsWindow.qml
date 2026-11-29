// On-demand wellbeing window; depends on the section shell and resets to Today only on explicit open commands.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets
import qs.Widgets

DFloatingWindow {
    id: root
    property string pluginId: "wellbeingInsights"
    property var pluginService: null
    title: I18n.trFor(pluginId, "Digital Wellbeing")
    readonly property real minimumExtent: Theme.fontSizeMedium * 30
    function widthWithin(preferred) {
        const available = (screen?.width ?? 0) - 2 * Theme.spacingL;
        return available > 0 ? Math.min(preferred, available) : preferred;
    }
    minimumSize: Qt.size(widthWithin(minimumExtent), heightWithin(minimumExtent, 2 * Theme.spacingL))
    implicitWidth: widthWithin(Theme.fontSizeMedium * 74)
    implicitHeight: heightWithin(Theme.fontSizeMedium * 57, 2 * Theme.spacingL)
    visible: false
    property bool openedOnce: false
    signal releaseRequested()
    onVisibleChanged: if (!visible && openedOnce) releaseRequested()
    onClosed: visible = false

    function showWindow(appId) {
        view.beginOpening();
        openedOnce = true;
        minimized = false;
        visible = true;
        if (appId) view.openApp(appId);
        const backing = content.Window.window;
        if (backing && typeof backing.requestActivate === "function") backing.requestActivate();
    }

    Item {
        id: content
        anchors.fill: parent
        DWindowHeader {
            id: titleBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            title: root.title
            controls: windowControls
            onCloseRequested: root.visible = false
        }
        InsightsView {
            id: view
            anchors.top: titleBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: Theme.spacingL
            anchors.rightMargin: Theme.spacingL
            anchors.bottomMargin: Theme.spacingL
            pluginId: root.pluginId
            pluginService: root.pluginService
            standalone: true
            live: root.visible && !root.minimized
        }
        FloatingWindowControls { id: windowControls; targetWindow: root }
    }
}
