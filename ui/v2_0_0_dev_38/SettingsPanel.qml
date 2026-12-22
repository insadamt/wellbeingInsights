// Every setting of the plugin: what is being recorded and what is stopping it, the archive and what can be done with
// it, and the keyboard shortcuts. Shared by the app and DMS's plugin settings.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets
import qs.Services
import "NetworkFormatDecimal.js" as Bytes
import "AiFormat.js" as Ai
import "Presentation.js" as Dates
import "Status.js" as Status
import "Tone.js" as Tone

Column {
    id: root
    objectName: "digitalActivitySettings"
    property var controller: null
    property bool live: true
    property bool showsShortcuts: true
    readonly property string today: controller?.currentDate || Dates.dateKey(new Date())
    readonly property string devices: controller?.keyboardState ?? "unavailable"
    readonly property string pointing: controller?.pointingState ?? "unavailable"
    readonly property string screens: controller?.screenState ?? "unavailable"
    readonly property bool recordsDevices: controller?.keyboardTracking ?? false
    readonly property string collectorFault: Status.isFault(devices) && devices !== "archive_error" ? Status.message("keyboard", devices) : pointing === "update_required" ? Status.message("pointing", pointing) : ""
    readonly property int interval: controller?.keyboardInterval ?? 60
    readonly property var archive: status.report
    signal wellbeingSettingsRequested()
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function duration(seconds) { return seconds < 60 ? tr("%1 s").arg(seconds) : seconds < 3600 ? tr("%1 min").arg(Math.round(seconds / 60)) : tr("%1 h").arg(Math.round(seconds / 3600)); }
    function closeSheets() { exportSheet.close(); confirm.close(); restore.close(); thin.close(); tasks.cancel(); }
    function chooseBackup() { tasks.pick("restore"); }

    CollectorSetup { id: setup; controller: root.controller }
    ArchiveTasks { id: tasks; controller: root.controller; today: root.today; onRestoreChosen: path => restore.ask(path, tasks.shortPath(path)); onFinished: status.ask() }
    ReportQuery { id: status; controller: root.controller; live: root.live; key: "archiveStatus"; pace: 5000; request: ({operation: "status"}) }
    Connections { target: root.controller; ignoreUnknownSignals: true; function onArchiveChanged() { status.refresh(); } }
    ExportSheet { id: exportSheet; today: root.today; firstDay: root.controller?.firstDayOfWeek ?? 1; onChosen: range => tasks.pick("export", range) }
    RestoreSheet { id: restore; controller: root.controller; onConfirmed: (path, settings) => tasks.run("restore", path, {take_settings: settings}); onOtherRequested: root.chooseBackup() }
    Sheet {
        id: confirm
        objectName: "archiveConfirmation"
        title: root.tr("Delete everything")
        danger: true
        primaryName: "archiveConfirm"
        primaryText: root.tr("Delete everything")
        onAccepted: { close(); tasks.run("clear", "", {}); }
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: root.tr("All recorded use, devices, networks and AI accounts will be deleted. Backups and DMS's own data stay. This cannot be undone.") }
        DButton { variant: "tonal"; iconName: "save"; text: root.tr("Save a backup first"); onClicked: { confirm.close(); tasks.pick("backup"); } }
    }

    Sheet {
        id: thin
        objectName: "archiveCopiesSheet"
        readonly property var copies: root.archive?.copies ?? ({count: 0, bytes: 0, older: 0, older_bytes: 0})
        title: root.tr("Delete older safety copies")
        danger: true
        primaryName: "archiveCopiesDelete"
        primaryText: root.tr("Delete %1").arg(copies.older)
        onAccepted: { close(); tasks.run("copies_delete", "", {}); }
        FigureTable { width: parent.width; widest: 1; fair: false; figures: [{label: root.tr("Copies"), value: String(thin.copies.older)}, {label: root.tr("Size"), value: Bytes.bytes(thin.copies.older_bytes)}] }
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: root.tr("Each is a whole archive from before an update or a restore. The newest one stays, and so do your own backups.") }
    }

    // ===== Recording =====
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Recording") }
        SettingRow {
            objectName: "settingsApps"
            text: root.tr("Apps and screen time")
            iconName: "schedule"
            live: root.controller?.sourceConnected ?? false
            fault: root.controller !== null && !root.controller.sourceAvailable
            detail: live ? root.tr("Recording") : fault ? root.tr("DMS Wellbeing is not available") : root.tr("Turned off in DMS")
            DButton { objectName: "trackingWellbeingLink"; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; iconName: "open_in_new"; iconSize: Theme.iconSizeSmall; text: root.width > Theme.fontSizeMedium * 32 ? root.tr("Limits and settings") : root.tr("Open"); tooltipText: root.tr("Limits and settings in DMS"); onClicked: root.wellbeingSettingsRequested() }
        }
        SettingRow {
            objectName: "activityTrackingRow"
            text: root.tr("Keyboard, mouse and screens")
            iconName: "devices"
            live: root.recordsDevices && ["tracking", "no_keyboard"].includes(root.devices)
            fault: root.recordsDevices && Status.isFault(root.devices)
            detail: !root.recordsDevices ? root.tr("Paused") : root.devices === "tracking" ? root.tr("Recording") : root.tr(Status.message("keyboard", root.devices))
            DToggle { objectName: "deviceTrackingToggle"; checked: root.recordsDevices; enabled: root.controller !== null; Accessible.name: root.tr("Record keyboard, mouse and screens"); onToggled: value => root.controller.setKeyboardTracking(value) }
        }
        SettingRow {
            objectName: "keyboardSetupButton"
            text: root.tr("Device collector")
            iconName: "memory"
            fault: setup.fault || !setup.busy && setup.message === "" && root.collectorFault !== ""
            detail: setup.busy ? root.tr("Installing… Your password is needed once.") : setup.message || (root.collectorFault ? root.tr(root.collectorFault) : root.tr("Installed"))
            DButton {
                objectName: "collectorInstall"
                variant: root.collectorFault !== "" ? "filled" : "text"
                textColor: root.collectorFault !== "" ? Theme.onPrimary : Theme.surfaceText
                buttonHeight: Theme.buttonHeightXS
                busy: setup.busy
                enabled: !setup.busy
                text: root.collectorFault === "" ? root.tr("Install again") : root.devices === "setup_required" ? root.tr("Install") : root.tr("Update")
                onClicked: setup.start()
            }
        }
        SettingRow {
            objectName: "settingsScreenProvider"
            visible: root.recordsDevices && ["awaiting_provider", "unavailable"].includes(root.screens)
            text: root.tr("Screen provider")
            iconName: "monitor"
            fault: true
            detail: root.controller?.screenProviderError ? String(root.controller.screenProviderError) : root.tr(Status.message("screens", root.screens))
            DButton { objectName: "digitalActivityScreenProvider"; buttonHeight: Theme.buttonHeightXS; busy: root.controller?.screenProviderBusy ?? false; enabled: !busy; text: root.tr("Enable"); onClicked: root.controller.enableScreenProvider() }
        }
        SettingRow {
            objectName: "settingsNetwork"
            text: root.tr("Network")
            iconName: "wifi"
            live: root.controller?.networkObserving ?? false
            detail: live ? root.tr("Recording") : root.tr("Waiting for DMS's network service")
        }
        SettingRow {
            objectName: "settingsAi"
            text: root.tr("AI agents")
            iconName: "smart_toy"
            live: !fault && !(root.controller?.aiImporting ?? false)
            fault: (root.controller?.aiImportError ?? "") !== ""
            detail: root.controller?.aiImporting ? root.tr("Reading logs…") : fault ? root.controller.aiImportError : root.archive?.ai_last_import ? root.tr("Logs read %1").arg(Dates.since(root.archive.ai_last_import, new Date(), text => root.tr(text), Qt.locale())) : root.tr("Logs of Codex and Claude Code")
            DButton { objectName: "settingsReadAi"; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; busy: root.controller?.aiImporting ?? false; enabled: !busy; text: root.tr("Read now"); onClicked: root.controller.refreshAi() }
        }
        SettingRow {
            objectName: "settingsInterval"
            last: true
            text: root.tr("Save device counts every")
            iconName: "timer"
            FilterMenu {
                menuName: "keyboardRefreshInterval"
                label: root.tr("Save device counts every")
                filters: false
                options: [1, 5, 10, 30, 60, 300, 900, 3600].concat(root.interval).filter((value, index, all) => all.indexOf(value) === index).sort((a, b) => a - b).map(value => ({value: String(value), label: root.duration(value)}))
                value: String(root.interval)
                onChosen: value => root.controller.setKeyboardInterval(Number(value))
            }
        }
    }

    // ===== Appearance =====
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Appearance") }
        SettingRow {
            id: changes
            readonly property bool roomy: width > Theme.fontSizeMedium * 36
            objectName: "settingsChanges"
            text: root.tr("Show changes as")
            iconName: "trending_up"
            // One change of each kind, as every badge will show it.
            Row {
                visible: changes.roomy
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: Theme.spacingM
                spacing: Theme.spacingM
                Change { focusPolicy: Qt.NoFocus; delta: ({seconds: 1, percent: 45}) }
                Change { focusPolicy: Qt.NoFocus; delta: ({seconds: -1, percent: -20}) }
            }
            SegmentedControl {
                objectName: "changeStyle"
                options: [{value: "percent", label: changes.roomy ? root.tr("Percentage") : "%", tip: root.tr("Percentage")}, {value: "multiple", label: changes.roomy ? root.tr("Multiplier") : "×", tip: root.tr("Multiplier")}]
                value: root.controller?.changeStyle ?? "percent"
                onChosen: value => root.controller.setChangeStyle(value)
            }
        }
        SettingRow {
            objectName: "settingsCompareWith"
            last: true
            text: root.tr("Compare with")
            iconName: "compare_arrows"
            SegmentedControl {
                objectName: "compareWith"
                options: [{value: "point", label: changes.roomy ? root.tr("Same point") : root.tr("Point"), tip: root.tr("Up to the same day and hour of the period before")}, {value: "whole", label: changes.roomy ? root.tr("Whole period") : root.tr("Whole"), tip: root.tr("All of the period before. Grey until its total is reached.")}]
                value: root.controller?.compareWith ?? "point"
                onChosen: value => root.controller.setCompareWith(value)
            }
        }
    }

    // ===== Archive =====
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Archive"); count: root.archive?.bytes ? [Bytes.bytes(root.archive.bytes), root.archive.since ? root.tr("since %1").arg(Ai.dateLabel(root.archive.since)) : ""].filter(part => part).join("  ·  ") : "" }
        component Task: SettingRow {
            id: task
            property string operation: ""
            property string button: ""
            property string buttonName: ""
            property string rest: ""
            property bool dangerous: false
            // A second, quieter thing to do.
            property string other: ""
            property string otherName: ""
            signal asked()
            signal otherAsked()
            detail: tasks.text(operation) || rest
            fault: tasks.failed(operation)
            DButton { objectName: task.otherName; visible: task.other !== ""; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; enabled: root.controller !== null && tasks.running === ""; text: task.other; onClicked: task.otherAsked() }
            DButton { objectName: task.buttonName; visible: task.button !== ""; variant: task.dangerous ? "text" : "tonal"; textColor: task.dangerous ? Tone.increase(Theme) : Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; busy: tasks.running === task.operation; enabled: root.controller !== null && tasks.running === ""; text: task.button; onClicked: task.asked() }
        }
        Task { operation: "backup"; text: root.tr("Back up"); iconName: "save"; rest: root.archive?.last_backup ? root.tr("Last saved %1").arg(Dates.since(root.archive.last_backup, new Date(), text => root.tr(text), Qt.locale())) : root.tr("Everything in one file"); button: root.tr("Save…"); buttonName: "archiveSaveBackup"; onAsked: tasks.pick("backup") }
        Task { operation: "restore"; text: root.tr("Restore"); iconName: "settings_backup_restore"; rest: root.tr("Replaces what is recorded now"); button: root.tr("Choose…"); buttonName: "archiveRestoreBackup"; onAsked: tasks.pick("restore")
            other: tasks.replaced ? root.tr("Undo…") : ""; otherName: "archiveUndoRestore"; onOtherAsked: restore.ask(tasks.replaced, tasks.shortPath(tasks.replaced)) }
        Task { operation: "export"; text: root.tr("Export app usage"); iconName: "table_chart"; rest: root.tr("Daily time per app, as CSV"); button: root.tr("Export…"); buttonName: "archiveExport"; onAsked: exportSheet.open() }
        SettingRow {
            objectName: "archiveStorageLocation"
            text: root.tr("Location")
            iconName: "folder"
            detail: tasks.shortPath(root.controller?.archiveLocation ?? "")
            DButton { objectName: "archiveOpenFolder"; variant: "tonal"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; text: root.tr("Open folder"); enabled: !!root.controller?.archiveLocation; onClicked: Quickshell.execDetached(["xdg-open", root.controller.archiveLocation.replace(/\/[^/]*$/, "")]) }
        }
        Task {
            readonly property var copies: root.archive?.copies ?? null
            operation: "copies_delete"
            // One copy is the least that stays, so there is nothing to do about it.
            visible: (copies?.older ?? 0) > 0 || tasks.text(operation) !== ""
            text: root.tr("Safety copies")
            iconName: "inventory_2"
            rest: root.tr("%1 from updates and restores").arg(copies?.count ?? 0) + "  ·  " + Bytes.bytes(copies?.bytes ?? 0)
            button: (copies?.older ?? 0) > 0 ? root.tr("Delete older…") : ""
            buttonName: "archiveCopies"
            onAsked: thin.open()
        }
        Task { operation: "clear"; last: true; text: root.tr("Delete everything"); iconName: "delete"; rest: root.tr("Backups stay"); button: root.tr("Delete…"); buttonName: "archiveDelete"; dangerous: true; onAsked: confirm.open() }
    }

    // ===== Shortcuts =====
    Column {
        objectName: "settingsShortcuts"
        width: parent.width
        visible: root.showsShortcuts
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Keyboard shortcuts") }
        FigureTable {
            width: parent.width
            fair: false
            figures: [
                {label: root.tr("Day, week, month, year, all"), value: "D  W  M  Y  A"}, {label: root.tr("Next, previous page"), value: "Ctrl+Tab  Ctrl+Shift+Tab"},
                {label: root.tr("Earlier, later"), value: "[  ]"}, {label: root.tr("Back"), value: "Esc  Alt+←"},
                {label: root.tr("Today"), value: "T"}, {label: root.tr("Search"), value: "Ctrl+F"}
            ]
        }
    }
}
