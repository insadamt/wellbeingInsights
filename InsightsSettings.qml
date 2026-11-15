// Archive status and explicit data controls; depends on the daemon and DMS confirmation modal.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Modals.Common

PluginSettings {
    id: root
    pluginId: "wellbeingInsights"
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property var selectionReport: controller?.results.selection ?? controller?.results.today ?? null
    ConfirmModal { id: confirmAction }

    StyledText {
        width: parent.width
        text: root.controller?.sourceConnected ? I18n.trFor(root.pluginId, "DMS tracking connected") : I18n.trFor(root.pluginId, "Showing saved history; DMS tracking is unavailable or disabled")
        wrapMode: Text.WordWrap
    }
    StyledText {
        width: parent.width
        text: I18n.trFor(root.pluginId, "Last successful sync: %1").arg(root.controller?.lastSync || "—")
        wrapMode: Text.WordWrap
    }
    StyledText {
        width: parent.width
        text: I18n.trFor(root.pluginId, "History is kept permanently on this device. Clearing DMS history does not clear this archive.")
        wrapMode: Text.WordWrap
    }
    DTextField {
        id: filePath
        width: parent.width
        labelText: I18n.trFor(root.pluginId, "Backup, restore, or CSV file path")
        placeholderText: I18n.trFor(root.pluginId, "Absolute path, for example /home/user/usage.json")
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingS
        enabled: !!root.controller && !root.controller.busy && !root.controller.importing
        DButton {
            text: I18n.trFor(root.pluginId, "Save JSON backup")
            enabled: filePath.text.length > 0
            onClicked: root.controller.runAction("backup", filePath.text, false)
        }
        DButton {
            text: I18n.trFor(root.pluginId, "Export selected period as CSV")
            enabled: filePath.text.length > 0 && !!root.selectionReport
            onClicked: root.controller.runAction("export", filePath.text, false, {
                start: root.selectionReport.current.start, end: root.selectionReport.current.end
            })
        }
        DButton {
            text: I18n.trFor(root.pluginId, "Restore JSON backup")
            enabled: filePath.text.length > 0
            variant: "tonal"
            onClicked: {
                const path = filePath.text;
                confirmAction.showWithOptions({
                    title: I18n.trFor(root.pluginId, "Replace archived history?"),
                    message: I18n.trFor(root.pluginId, "The backup will replace this archive. A recovery copy is saved first. DMS history is unchanged."),
                    confirmText: I18n.trFor(root.pluginId, "Restore"),
                    danger: true,
                    onConfirm: () => root.controller.runAction("restore", path, true)
                });
            }
        }
        DButton {
            text: I18n.trFor(root.pluginId, "Clear plugin archive")
            variant: "tonal"
            danger: true
            onClicked: confirmAction.showWithOptions({
                title: I18n.trFor(root.pluginId, "Delete archived usage?"),
                message: I18n.trFor(root.pluginId, "Deletes this plugin's history only. DMS history is unchanged. Today's DMS totals will be imported again when tracking syncs."),
                confirmText: I18n.trFor(root.pluginId, "Delete"),
                danger: true,
                onConfirm: () => root.controller.runAction("clear", "", true)
            })
        }
    }
    StyledText {
        width: parent.width
        text: root.controller?.errorMessage || root.controller?.actionMessage || ""
        color: root.controller?.errorMessage ? Theme.error : Theme.surfaceVariantText
        wrapMode: Text.WrapAnywhere
    }
}
