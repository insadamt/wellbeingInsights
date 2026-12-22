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
    function closeSheets() { exportSheet.close(); confirm.close(); tasks.cancel(); }

    CollectorSetup { id: setup; controller: root.controller }
    ArchiveTasks { id: tasks; controller: root.controller; today: root.today; onRestoreChosen: path => confirm.ask("restore", path); onArchiveReplaced: status.ask() }
    ReportQuery { id: status; controller: root.controller; live: root.live; key: "archiveStatus"; pace: 5000; request: ({operation: "status"}) }
    Connections { target: root.controller; ignoreUnknownSignals: true; function onArchiveChanged() { status.refresh(); } }
    ExportSheet { id: exportSheet; today: root.today; firstDay: root.controller?.firstDayOfWeek ?? 1; onChosen: range => tasks.pick("export", range) }
    Sheet {
        id: confirm
        objectName: "archiveConfirmation"
        property string operation: "clear"
        property string path: ""
        function ask(next, file) { operation = next; path = file ?? ""; open(); }
        title: operation === "restore" ? root.tr("Restore this backup") : root.tr("Delete everything")
        danger: true
        primaryName: "archiveConfirm"
        primaryText: operation === "restore" ? root.tr("Restore") : root.tr("Delete everything")
        onAccepted: { close(); tasks.run(operation, path, {}); }
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; visible: confirm.operation === "restore"; text: tasks.shortPath(confirm.path); textFormat: Text.PlainText; font.weight: Theme.fontWeightMedium; wrapMode: Text.WrapAnywhere }
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: confirm.operation === "restore" ? root.tr("It replaces everything recorded until now. A copy of the current archive is saved first.") : root.tr("All recorded use, devices, networks and AI accounts will be deleted. Backups and DMS's own data stay. This cannot be undone.") }
        DButton { visible: confirm.operation === "clear"; variant: "tonal"; iconName: "save"; text: root.tr("Save a backup first"); onClicked: { confirm.close(); tasks.pick("backup"); } }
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
            signal asked()
            detail: tasks.text(operation) || rest
            fault: tasks.failed(operation)
            DButton { objectName: task.buttonName; variant: task.dangerous ? "text" : "tonal"; textColor: task.dangerous ? Tone.increase(Theme) : Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; busy: tasks.running === task.operation; enabled: root.controller !== null && tasks.running === ""; text: task.button; onClicked: task.asked() }
        }
        Task { operation: "backup"; text: root.tr("Back up"); iconName: "save"; rest: root.tr("Everything in one file"); button: root.tr("Save…"); buttonName: "archiveSaveBackup"; onAsked: tasks.pick("backup") }
        Task { operation: "restore"; text: root.tr("Restore"); iconName: "settings_backup_restore"; rest: root.tr("Replaces what is recorded now"); button: root.tr("Choose…"); buttonName: "archiveRestoreBackup"; onAsked: tasks.pick("restore") }
        Task { operation: "export"; text: root.tr("Export app usage"); iconName: "table_chart"; rest: root.tr("Daily time per app, as CSV"); button: root.tr("Export…"); buttonName: "archiveExport"; onAsked: exportSheet.open() }
        SettingRow {
            objectName: "archiveStorageLocation"
            text: root.tr("Location")
            iconName: "folder"
            detail: tasks.shortPath(root.controller?.archiveLocation ?? "")
            DButton { objectName: "archiveOpenFolder"; variant: "tonal"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; text: root.tr("Open folder"); enabled: !!root.controller?.archiveLocation; onClicked: Quickshell.execDetached(["xdg-open", root.controller.archiveLocation.replace(/\/[^/]*$/, "")]) }
        }
        Task { operation: "clear"; last: true; text: root.tr("Delete everything"); iconName: "delete"; rest: root.tr("Backups stay"); button: root.tr("Delete…"); buttonName: "archiveDelete"; dangerous: true; onAsked: confirm.ask("clear") }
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
