// Archive settings for backups, export, and storage controls. Uses the shared daemon and file dialogs.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import qs.Modals.Common
import "Presentation.js" as Dates

Column {
    id: root
    objectName: "wellbeingArchiveControls"
    property string pluginId: "wellbeingInsights"
    property var controller: null
    property var selectionReport: null
    property var initialSelection: selectionReport ? ({kind: selectionReport.period, anchor: selectionReport.current.start, start: selectionReport.current.start, end: selectionReport.current.end}) : ({kind: "day", anchor: Dates.dateKey(new Date())})
    property string exportQueryKey: "settingsExport"
    property bool live: visible && (Window.window?.visible ?? false)
    property bool storageExpanded: false
    property string actionToken: ""
    property string pendingOperation: ""
    property string feedbackOperation: ""
    property string feedback: ""
    property bool feedbackError: false
    property var returnFocus: null
    property var pickedExportRange: null
    readonly property bool actionPending: pendingOperation !== ""
    spacing: Theme.spacingM
    onLiveChanged: if (!live) picker.cancel()
    function resetForOpening() { picker.cancel(); storageExpanded = false; feedback = ""; pendingOperation = ""; exportPeriod.reset(initialSelection); }
    function handleEscape() { if (picker.opened) { picker.cancel(); return true; } return exportPeriod.handleEscape(); }
    function pick(operation, button) {
        returnFocus = button;
        pickedExportRange = operation === "export" ? exportPeriod.range : null;
        const date = controller?.currentDate || Dates.dateKey(new Date());
        const title = operation === "backup" ? "Save archive backup" : operation === "restore" ? "Choose backup to restore" : "Export usage as CSV";
        picker.show(operation, I18n.trFor(pluginId, title), operation === "backup" ? "wellbeing-" + date + ".json" : operation === "export" ? "wellbeing-" + date + ".csv" : "");
    }
    function execute(operation, path, exportRange = exportPeriod.range) {
        if (actionPending || !controller) return;
        if (operation === "export" && !exportRange) return;
        if (operation !== "clear" && !path.startsWith("/")) {
            feedbackOperation = operation; feedbackError = true;
            feedback = I18n.trFor(pluginId, "Choose an absolute file path."); return;
        }
        if (operation === "restore") {
            confirmAction.showWithOptions({title: I18n.trFor(pluginId, "Replace archived history?"), message: I18n.trFor(pluginId, "Replaces plugin history, app identities and icons. A complete recovery backup is saved first. DMS history stays unchanged.\n\nBackup: %1").arg(path), confirmText: I18n.trFor(pluginId, "Restore"), danger: true, onConfirm: () => root.run(operation, path)});
        } else run(operation, path, exportRange);
    }
    function run(operation, path, exportRange = null) {
        if (!controller || actionPending) return;
        pendingOperation = operation; feedbackOperation = operation; feedback = ""; feedbackError = false;
        actionToken = controller.runAction(operation, path, operation === "restore" || operation === "clear", operation === "export" ? exportRange : {});
    }
    function messageFor(operation) {
        return pendingOperation === operation ? I18n.trFor(pluginId, "Working…") : feedbackOperation === operation ? feedback : "";
    }
    Connections {
        target: root.controller
        function onActionCompleted(operation, result, requestToken) {
            if (root.pendingOperation !== operation || root.actionToken !== requestToken) return;
            root.pendingOperation = ""; root.feedbackError = false;
            root.feedback = operation === "clear" ? I18n.trFor(root.pluginId, "Plugin archive cleared.") : operation === "restore" ? I18n.trFor(root.pluginId, "Restored. Recovery backup: %1").arg(result.recovery_backup || "") : I18n.trFor(root.pluginId, "Saved: %1").arg(result.path || "");
        }
        function onActionFailed(operation, message, requestToken) {
            if (root.pendingOperation !== operation || root.actionToken !== requestToken) return;
            root.pendingOperation = ""; root.feedbackError = true; root.feedback = message;
        }
    }
    ConfirmModal { id: confirmAction; objectName: "archiveConfirmation" }
    ArchiveFilePicker {
        id: picker
        onChosen: (operation, path) => root.execute(operation, path, root.pickedExportRange)
        onDismissed: { root.pickedExportRange = null; if (root.live && root.returnFocus) {
            if (typeof root.returnFocus.focusAction === "function") root.returnFocus.focusAction();
            else root.returnFocus.forceActiveFocus();
        } }
    }
    function tr(label) { return I18n.trFor(pluginId, label); }

    component Surface: Rectangle {
        default property alias fields: content.data
        width: parent.width
        height: content.implicitHeight + Theme.spacingS * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, 0.18)
        Column {
            id: content
            x: Theme.spacingM
            y: Theme.spacingS
            width: Math.max(0, parent.width - x * 2)
            spacing: Theme.spacingS
        }
    }
    component Separator: Rectangle {
        width: parent.width
        height: Theme.outlineWidth
        color: Theme.withAlpha(Theme.outline, 0.26)
    }
    component SectionTitle: StyledText {
        width: parent.width
        font.weight: Theme.fontWeightMedium
        wrapMode: Text.WordWrap
        Accessible.role: Accessible.Heading
    }
    component ArchiveRow: Item {
        id: row
        required property string title
        property string subtitle: ""
        required property string iconName
        property string endIcon: "chevron_right"
        property bool actionable: false
        property bool danger: false
        width: parent.width
        height: Math.max(56, contentRow.implicitHeight + Theme.spacingS * 2)
        signal activated()
        Accessible.ignored: actionable
        Accessible.name: title + (subtitle ? ", " + subtitle : "")

        function focusAction() { hitArea.forceActiveFocus(); }
        DListItem {
            id: hitArea
            visible: row.actionable
            z: 0
            anchors.fill: parent
            Accessible.role: Accessible.Button
            Accessible.name: row.title
            Accessible.description: row.subtitle
            onClicked: row.activated()
        }
        RowLayout {
            id: contentRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingM
            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Math.min(10, Theme.cornerRadius)
                color: Theme.withAlpha(row.danger ? Theme.error : Theme.surfaceText, 0.09)
                DIcon {
                    anchors.centerIn: parent
                    name: row.iconName
                    size: Theme.iconSizeMedium
                    color: row.danger ? Theme.error : Theme.surfaceText
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 3
                StyledText {
                    Layout.fillWidth: true
                    text: row.title
                    color: row.danger ? Theme.error : Theme.surfaceText
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.Wrap
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: row.subtitle !== ""
                    text: row.subtitle
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                }
            }
            DIcon {
                visible: row.endIcon !== ""
                name: row.endIcon
                size: Theme.iconSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
            }
        }
    }
    component Feedback: StyledText {
        width: parent.width
        visible: text !== ""
        color: root.feedbackError ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.62)
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.WrapAnywhere
    }

    SectionTitle {
        text: root.tr("Archive")
        font.pixelSize: Theme.fontSizeXLarge
    }
    Surface {
        objectName: "archiveLocalCard"
        ArchiveRow {
            title: root.tr("Local archive")
            subtitle: root.controller?.lastSync
                ? root.tr("Last synced %1").arg(Dates.syncLabel(root.controller.lastSync, Qt.locale()))
                : root.controller?.sourceConnected ? root.tr("Tracking connected") : root.tr("Showing saved history")
            iconName: "database"
            endIcon: "storage"
        }
        Separator {}
        RowLayout {
            width: parent.width
            spacing: Theme.spacingXS
            Repeater {
                model: [{label: "Wellbeing", icon: "monitor_heart"}, {label: "Devices", icon: "devices"}, {label: "Network", icon: "wifi"}]
                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.minimumWidth: 0
                    spacing: Theme.spacingXS
                    DIcon {
                        Layout.alignment: Qt.AlignHCenter
                        name: parent.modelData.icon
                        size: Theme.iconSizeMedium
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.tr(parent.modelData.label)
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }

    SectionTitle { text: root.tr("Backups") }
    Surface {
        objectName: "archiveBackupsCard"
        ArchiveRow {
            id: backupButton
            objectName: "archiveSaveBackup"
            title: root.tr("Save backup")
            subtitle: root.tr("Create a copy of your archive")
            iconName: "save"
            actionable: true
            enabled: !!root.controller && !root.actionPending
            onActivated: root.pick("backup", backupButton)
        }
        Separator {}
        ArchiveRow {
            id: restoreButton
            objectName: "archiveRestoreBackup"
            title: root.tr("Restore backup")
            subtitle: root.tr("Import an existing backup")
            iconName: "restore"
            actionable: true
            enabled: !!root.controller && !root.actionPending
            onActivated: root.pick("restore", restoreButton)
        }
        Feedback { text: root.messageFor("backup") || root.messageFor("restore") }
    }

    SectionTitle { text: root.tr("Export usage") }
    Surface {
        objectName: "archiveExportCard"
        ArchiveRow {
            title: root.tr("CSV export")
            subtitle: root.tr("Export app usage for a selected period")
            iconName: "table_chart"
            endIcon: ""
        }
        Separator {}
        ExportPeriod {
            id: exportPeriod
            width: parent.width
            controller: root.controller
            queryKey: root.exportQueryKey
            initialSelection: root.initialSelection
            live: root.live
            embedded: true
        }
        DButton {
            id: exportButton
            objectName: "archiveExportCsv"
            anchors.right: parent.right
            maximumWidth: parent.width
            buttonHeight: Theme.buttonHeightXS
            variant: "filled"
            text: root.tr("Export CSV")
            iconName: "download"
            enabled: !!root.controller && !root.actionPending && exportPeriod.ready
            onClicked: root.pick("export", exportButton)
        }
        Feedback {
            text: root.messageFor("export") || exportPeriod.feedback
            color: root.feedbackError || exportPeriod.queryFailed ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.62)
        }
    }

    SectionTitle { text: root.tr("Storage") }
    Surface {
        objectName: "archiveStorageCard"
        ArchiveRow {
            objectName: "archiveStorageLocation"
            title: root.tr("Archive location")
            subtitle: root.storageExpanded ? "" : root.tr("Show where the archive is stored")
            iconName: "folder"
            endIcon: root.storageExpanded ? "expand_less" : "expand_more"
            actionable: true
            onActivated: root.storageExpanded = !root.storageExpanded
        }
        StyledText {
            objectName: "archiveStoragePath"
            width: parent.width
            visible: root.storageExpanded
            text: root.controller?.archiveLocation ?? ""
            textFormat: Text.PlainText
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WrapAnywhere
        }
        Separator {}
        ArchiveRow {
            objectName: "archiveDelete"
            title: root.tr("Delete archive")
            subtitle: root.tr("Remove saved Digital Activity history")
            iconName: "delete"
            actionable: true
            danger: true
            enabled: !!root.controller && !root.actionPending
            onActivated: confirmAction.showWithOptions({
                title: root.tr("Delete the complete plugin archive?"),
                message: root.tr("Deletes saved usage, app groups and icons. External backups and DMS data remain unchanged. Today's counters may return on the next sync."),
                confirmText: root.tr("Delete archive"),
                danger: true,
                onConfirm: () => root.run("clear", "")
            })
        }
        Feedback { text: root.messageFor("clear") }
    }
}
