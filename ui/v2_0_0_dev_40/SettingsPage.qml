// Settings inside the app; the content is shared with DMS's plugin settings.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Page {
    id: root
    objectName: "digitalActivitySettingsPage"
    usesPeriod: false
    signal wellbeingSettingsRequested()
    function chooseBackup() { panel.chooseBackup(); }
    function resetForOpening() { panel.closeSheets(); scroll.contentY = 0; }
    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: panel.implicitHeight + Theme.spacingL
        SettingsPanel { id: panel; x: Theme.spacingM; width: scroll.width - Theme.spacingM * 2; controller: root.controller; live: root.live; onWellbeingSettingsRequested: root.wellbeingSettingsRequested() }
    }
}
