// What a backup holds beside what is recorded now, before one takes the place of the other. The file is read exactly as
// a restore reads it, so a damaged one is refused here. Depends on backup_check.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "NetworkFormatDecimal.js" as Bytes
import "Tracks.js" as Tracks

Sheet {
    id: root
    objectName: "archiveRestoreSheet"
    property var controller: null
    property string path: ""
    property string shownPath: ""
    property bool takesSettings: true
    readonly property var seen: check.report
    // True when a figure on the right is visibly larger than the one the file brings: then the button is a warning.
    readonly property bool loses: seen !== null && Tracks.TRACKS.some(track => {
        const held = seen.backup.totals[track.id], now = seen.archive.totals[track.id];
        return !kept(track) && (now ?? 0) > (held ?? 0) && Tracks.total(track, now) !== Tracks.total(track, held);
    })
    signal confirmed(string path, bool settings)
    signal otherRequested()
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    // Files from before AI Activity leave the AI use on this computer alone.
    function kept(track) { return track.id === "ai" && seen.keeps_ai; }
    function savedAt(stamp) { return new Date(stamp).toLocaleString(Qt.locale(), "d MMM yyyy, HH:mm"); }
    function ask(next, shown) {
        path = next;
        shownPath = shown;
        takesSettings = true;
        check.clear();
        open();
    }

    title: tr("Restore this backup")
    primaryName: "archiveConfirm"
    primaryText: tr("Restore")
    primaryEnabled: seen !== null && !check.loading
    danger: loses
    onAccepted: { const settings = seen.settings && takesSettings; close(); confirmed(path, settings); }

    ReportQuery { id: check; controller: root.controller; live: root.visible; key: "backupCheck"; request: root.path ? ({operation: "backup_check", path: root.path}) : null }

    Column {
        width: parent.width
        spacing: Theme.spacingXS
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: root.shownPath; textFormat: Text.PlainText; font.weight: Theme.fontWeightMedium; wrapMode: Text.WrapAnywhere }
        Caption { objectName: "archiveBackupAge"; width: parent.width; visible: check.error === ""; text: root.seen ? [root.seen.saved ? root.tr("Saved %1").arg(root.savedAt(root.seen.saved)) : "", Bytes.bytes(root.seen.bytes)].filter(part => part).join("  ·  ") : root.tr("Reading the file…") }
    }
    DataTable {
        objectName: "archiveBackupContents"
        width: parent.width
        loading: check.loading
        placeholders: Tracks.TRACKS.length + 1
        columns: [{label: root.tr("Recorded"), sortable: false}, {label: root.tr("In the backup"), width: 7.6, sortable: false}, {label: root.tr("Now"), width: 7.2, sortable: false}]
        rows: !root.seen ? [] : [{id: "since", icon: "event", cells: [root.tr("Since")].concat([root.seen.backup, root.seen.archive].map(side => side.since ? Ai.dateLabel(side.since) : "—"))}]
            .concat(Tracks.all(root.tr).map(track => ({id: track.id, icon: track.icon, cells: [track.label, root.kept(track) ? {text: root.tr("Kept"), dim: true} : Tracks.total(track, root.seen.backup.totals[track.id]), Tracks.total(track, root.seen.archive.totals[track.id])]})))
    }
    DToggle {
        objectName: "archiveRestoreSettings"
        visible: root.seen?.settings ?? false
        // The switch keeps its own inset; pulled out, its text and handle meet the edges of the table.
        x: -Theme.spacingM
        width: parent.width + Theme.spacingM * 2
        text: root.tr("Settings and dashboard tiles too")
        checked: root.takesSettings
        onToggled: value => root.takesSettings = value
    }
    Caption { visible: root.seen !== null; width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 3; text: root.loses ? root.tr("More is recorded now than the backup holds. A copy of it is saved first.") : root.tr("A copy of what is recorded now is saved first.") }
    EmptyState {
        width: parent.width
        visible: check.error !== ""
        fault: true
        iconName: "error"
        text: check.error
        actionText: root.tr("Choose another file")
        actionName: "archiveOtherBackup"
        onActivated: { root.close(); root.otherRequested(); }
    }
}
