// Persistent archive destination with a bounded form width; depends on shared DataControls and DMS scrolling.
import QtQuick
import qs.Common

Item {
    id: root
    property var controller: null
    property var report: null
    property var selection: ({kind: "day"})
    property bool live: false
    function handleEscape() { return controls.handleEscape(); }
    function resetForOpening() { controls.resetForOpening(); }
    ActivityFormScroll {
        anchors.fill: parent
        contentHeight: content.implicitHeight + Theme.spacingM
        Column {
            id: content
            width: Math.min(parent.width, 800)
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spacingM
            DataControls { id: controls; width: parent.width; controller: root.controller; selectionReport: root.report; initialSelection: root.selection; exportQueryKey: "archiveExport"; live: root.live }
        }
    }
}
