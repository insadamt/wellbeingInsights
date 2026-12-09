// Manual AI accounts: activity periods that attribute usage by day, unassigned activity, and dated bills.
// Usage is never assigned from bills; deleting an account removes its periods and bills, not usage.
// A bill shows the amount charged as saved, with its VAT only when VAT was recorded. A summary
// strip totals accounts, bills and unassigned days; each account is an AiAccountCard.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Column {
    id: root
    objectName: "aiAccounts"
    property var listing: null
    property bool busy: false
    property string actionError: ""
    property string today: ""
    property string form: ""
    property var draft: null
    signal actionRequested(string operation, var draft)
    readonly property var accounts: listing?.accounts ?? []
    readonly property var unassigned: listing?.unassigned ?? []
    readonly property var billedTotals: {
        const totals = {};
        for (const account of accounts)
            for (const item of account.spent) totals[item.currency] = (totals[item.currency] ?? 0) + item.amount_cents;
        return Object.keys(totals).sort().map(code => Ai.money(totals[code], code));
    }
    readonly property int unassignedDays: unassigned.reduce((sum, gap) => sum + Ai.dayCount(gap.start, gap.end, today), 0)
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function begin(kind, value) { draft = value ?? {}; form = kind; }
    function completed(operation) { form = ""; draft = null; }
    function handleEscape() {
        if (form === "") return false;
        if (formLoader.item?.handleEscape()) return true;
        form = "";
        draft = null;
        return true;
    }
    function remove(operation, id, title, message) { begin("delete", {operation: operation, id: id, title: title, message: message}); }

    // ===== Forms =====
    Loader {
        id: formLoader
        width: parent.width
        active: ["account", "period", "bill"].includes(root.form)
        visible: active
        sourceComponent: AiAccountForm {
            kind: root.form
            draft: root.draft
            accounts: root.accounts
            presets: root.listing?.presets ?? []
            today: root.today
            vatBp: root.listing?.vat_bp ?? 2000
            busy: root.busy
            error: root.actionError
            onSaved: (operation, payload) => root.actionRequested(operation, payload)
            onCancelled: root.handleEscape()
        }
    }
    DCard {
        objectName: "aiDeleteConfirmation"
        width: parent.width
        visible: root.form === "delete"
        implicitHeight: deleteBody.implicitHeight + 2 * pad
        Column {
            id: deleteBody
            width: parent.width
            spacing: Theme.spacingS
            StyledText { width: parent.width; text: root.draft?.title ?? ""; textFormat: Text.PlainText; font.weight: Theme.fontWeightMedium; wrapMode: Text.Wrap }
            StyledText { width: parent.width; text: root.draft?.message ?? ""; color: Theme.surfaceVariantText; wrapMode: Text.Wrap }
            StyledText { width: parent.width; visible: root.actionError !== ""; text: root.actionError; color: Theme.error; wrapMode: Text.Wrap }
            Flow {
                width: parent.width
                spacing: Theme.spacingS
                DButton { variant: "text"; buttonHeight: Theme.buttonHeightXS; text: root.tr("Cancel"); enabled: !root.busy; onClicked: root.handleEscape() }
                DButton {
                    objectName: "aiDeleteConfirm"
                    variant: "filled"
                    danger: true
                    buttonHeight: Theme.buttonHeightXS
                    iconName: "delete_outline"
                    text: root.tr("Delete")
                    enabled: !root.busy
                    onClicked: root.actionRequested(root.draft.operation, {id: root.draft.id})
                }
            }
        }
    }

    // ===== Summary =====
    Grid {
        id: summary
        objectName: "aiAccountsSummary"
        width: parent.width
        visible: root.form === "" && root.accounts.length > 0
        columns: width >= 520 ? 3 : 1
        spacing: Theme.spacingS
        Repeater {
            model: [
                {icon: "group", label: "Accounts", value: Ai.count(root.accounts.length)},
                {icon: "receipt_long", label: "Billed", value: root.billedTotals.length ? root.billedTotals.join(" · ") : "—"},
                {icon: "help_outline", label: "Unassigned", value: root.unassignedDays > 0
                    ? Ai.count(root.unassignedDays) + " " + root.tr(root.unassignedDays === 1 ? "day" : "days") : root.tr("None")}
            ]
            DCard {
                id: stat
                required property var modelData
                width: (summary.width - (summary.columns - 1) * summary.spacing) / summary.columns
                pad: Theme.spacingM
                color: Theme.surfaceContainerHigh
                border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
                implicitHeight: statRow.implicitHeight + pad * 2
                RowLayout {
                    id: statRow
                    width: parent.width
                    spacing: Theme.spacingS
                    DIcon { name: stat.modelData.icon; size: Theme.iconSizeMedium; color: Theme.surfaceVariantText }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0
                        StyledText { text: root.tr(stat.modelData.label); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
                        StyledText { Layout.fillWidth: true; text: stat.modelData.value; font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
                    }
                }
            }
        }
    }

    // ===== Unassigned activity =====
    Column {
        objectName: "aiUnassigned"
        width: parent.width
        spacing: Theme.spacingS
        visible: root.form === "" && root.unassigned.length > 0
        StyledText { text: root.tr("Unassigned activity"); font.weight: Theme.fontWeightMedium }
        StyledText {
            width: parent.width
            visible: root.accounts.length > 0
            text: root.tr("Days with usage that no account covers. Assign them to count them for an account.")
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        StyledText {
            width: parent.width
            visible: root.accounts.length === 0
            text: root.tr("Add an account to assign this activity.")
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        Repeater {
            model: root.unassigned
            DCard {
                id: gap
                required property var modelData
                objectName: "aiUnassignedRow"
                width: root.width
                pad: Theme.spacingM
                implicitHeight: gapRow.implicitHeight + pad * 2
                RowLayout {
                    id: gapRow
                    width: parent.width
                    spacing: Theme.spacingS
                    DIcon { name: Ai.agentIcon(gap.modelData.provider); size: Theme.iconSizeSmall; color: Theme.surfaceText }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0
                        StyledText { Layout.fillWidth: true; text: Ai.agentName(gap.modelData.provider) + " · " + Ai.rangeLabel(gap.modelData.start, gap.modelData.end, root.tr("ongoing")); elide: Text.ElideRight }
                        StyledText {
                            Layout.fillWidth: true
                            text: Ai.count(gap.modelData.responses) + " " + root.tr("responses") + " · "
                                + Ai.count(Ai.dayCount(gap.modelData.start, gap.modelData.end, root.today)) + " " + root.tr("days")
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                            elide: Text.ElideRight
                        }
                    }
                    DButton {
                        objectName: "aiAssign"
                        text: root.tr("Assign")
                        iconName: "assignment_ind"
                        variant: "tonal"
                        buttonHeight: Theme.buttonHeightXS
                        enabled: root.accounts.length > 0 && !root.busy
                        onClicked: root.begin("period", {provider: gap.modelData.provider, start: gap.modelData.start, end: gap.modelData.end})
                    }
                }
            }
        }
    }

    // ===== Accounts =====
    DCard {
        objectName: "aiNoAccounts"
        width: parent.width
        visible: root.form === "" && root.accounts.length === 0
        implicitHeight: emptyBody.implicitHeight + pad * 2
        Column {
            id: emptyBody
            width: parent.width
            spacing: Theme.spacingM
            DIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "manage_accounts"; size: Theme.iconSizeLarge * 1.5; color: Theme.surfaceVariantText }
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("No accounts yet. Accounts are added by hand, and activity counts for an account only on the days you assign.")
                color: Theme.surfaceVariantText
                wrapMode: Text.Wrap
            }
            DButton {
                objectName: "aiEmptyAddAccount"
                anchors.horizontalCenter: parent.horizontalCenter
                buttonHeight: Theme.buttonHeightXS
                variant: "tonal"
                iconName: "add"
                text: root.tr("Add account")
                enabled: !root.busy
                onClicked: root.begin("account", null)
            }
        }
    }
    Repeater {
        model: root.form === "" ? root.accounts : []
        AiAccountCard {
            required property var modelData
            width: root.width
            account: modelData
            today: root.today
            busy: root.busy
            onEditRequested: (kind, draft) => root.begin(kind, draft)
            onDeleteRequested: (operation, id, title, message) => root.remove(operation, id, title, message)
        }
    }
}
