// Persistent archive destination with a bounded form width; depends on shared DataControls and DMS scrolling.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root
    property var controller: null
    property var report: null
    property var selection: ({kind: "day"})
    property bool live: false
    function handleEscape() { return controls.handleEscape(); }
    function resetForOpening() { controls.resetForOpening(); }
    DFlickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        Column {
            id: content
            width: Math.min(parent.width, 800)
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spacingM
            StyledText { text: I18n.trFor("wellbeingInsights", "Archive & backups"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium }
            StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Manage your saved history, backup files and exports."); color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
            DataControls { id: controls; width: parent.width; controller: root.controller; selectionReport: root.report; initialSelection: root.selection; exportQueryKey: "archiveExport"; live: root.live }
        }
    }
}
