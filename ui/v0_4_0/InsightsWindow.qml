// Dedicated resizable wellbeing window; shares the daemon and archive while retaining independent period selection.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets

FloatingWindow {
    id: root
    property string pluginId: "wellbeingInsights"
    property var pluginService: null
    readonly property bool isFloatingWindowSurface: true
    title: I18n.trFor(pluginId, "Digital Wellbeing")
    minimumSize: Qt.size(420, 420)
    implicitWidth: 1040
    implicitHeight: 800
    color: Theme.surface
    visible: false
    onClosed: visible = false

    function showWindow() {
        minimized = false;
        visible = true;
        const backing = content.Window.window;
        if (backing && typeof backing.requestActivate === "function") backing.requestActivate();
    }

    Item {
        id: content
        readonly property bool isFloatingWindowSurface: true
        property bool disablePopupTransparency: true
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
