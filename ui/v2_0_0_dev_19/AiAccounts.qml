// Manual AI accounts: activity periods that attribute usage by day, unassigned activity, and dated bills.
// Usage is never assigned from bills; deleting an account removes its periods and bills, not usage.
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
    readonly property var owners: ({personal: "Personal", company: "Company", other: "Other"})
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function begin(kind, value) { draft = value ?? {}; form = kind; }
    function completed(operation) { form = ""; draft = null; }
    function handleEscape() {
        if (form === "") return false;
        form = "";
        draft = null;
        return true;
    }
    function remove(operation, id, title, message) { begin("delete", {operation: operation, id: id, title: title, message: message}); }

    // ===== Forms =====
    Loader {
        width: parent.width
        active: ["account", "period", "bill"].includes(root.form)
        visible: active
        sourceComponent: AiAccountForm {
            kind: root.form
            draft: root.draft
            accounts: root.accounts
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

    // ===== Unassigned activity =====
    Column {
        objectName: "aiUnassigned"
        width: parent.width
        spacing: Theme.spacingS
        visible: root.form === "" && root.unassigned.length > 0
        StyledText { text: root.tr("Unassigned activity"); font.weight: Theme.fontWeightMedium }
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
                        StyledText { Layout.fillWidth: true; text: Ai.agentName(gap.modelData.provider) + " · " + Ai.dateRange(gap.modelData.start, gap.modelData.end); elide: Text.ElideRight }
                        StyledText { text: Ai.count(gap.modelData.responses) + " " + root.tr("responses"); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
                    }
                    DButton {
                        objectName: "aiAssign"
                        text: root.tr("Assign")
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
        implicitHeight: emptyText.implicitHeight + pad * 2
        StyledText {
            id: emptyText
            width: parent.width
            text: root.tr("No accounts yet. Accounts are added by hand, and activity counts for an account only on the days you assign.")
            color: Theme.surfaceVariantText
            wrapMode: Text.Wrap
        }
    }
    Repeater {
        model: root.form === "" ? root.accounts : []
        DCard {
            id: account
            required property var modelData
            objectName: "aiAccountCard"
            width: root.width
            color: Theme.surfaceContainerHigh
            border.color: Theme.withAlpha(Theme.outline, 0.32)
            implicitHeight: accountBody.implicitHeight + pad * 2
            Column {
                id: accountBody
                width: parent.width
                spacing: Theme.spacingS
                RowLayout {
                    width: parent.width
                    spacing: Theme.spacingS
                    DIcon { name: account.modelData.owner === "company" ? "business" : account.modelData.owner === "personal" ? "person" : "category"; size: Theme.iconSizeMedium; color: Theme.surfaceText }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0
                        StyledText { Layout.fillWidth: true; text: account.modelData.name; textFormat: Text.PlainText; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
                        StyledText {
                            Layout.fillWidth: true
                            text: root.tr(root.owners[account.modelData.owner] ?? "Other")
                                + (account.modelData.spent.length ? " · " + root.tr("Billed") + " " + account.modelData.spent.map(item => Ai.money(item.amount_cents, item.currency)).join(", ") : "")
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                            elide: Text.ElideRight
                        }
                    }
                    DActionButton {
                        objectName: "aiAccountEdit"
                        iconName: "edit"
                        tooltipText: root.tr("Edit account")
                        Accessible.name: tooltipText
                        enabled: !root.busy
                        onClicked: root.begin("account", {id: account.modelData.id, name: account.modelData.name, owner: account.modelData.owner})
                    }
                    DActionButton {
                        objectName: "aiAccountDelete"
                        iconName: "delete_outline"
                        tooltipText: root.tr("Delete account")
                        Accessible.name: tooltipText
                        enabled: !root.busy
                        onClicked: root.remove("ai_account_delete", account.modelData.id, account.modelData.name,
                                               root.tr("Deletes the account, its activity periods and bills. Usage history is kept and becomes unassigned."))
                    }
                }
                Section {
                    title: root.tr("Activity periods")
                    entries: account.modelData.periods.map(period => ({
                        id: period.id, icon: Ai.agentIcon(period.provider), operation: "ai_period_delete",
                        text: Ai.agentName(period.provider) + " · " + (period.end ? Ai.dateRange(period.start, period.end) : period.start + " – " + root.tr("ongoing")),
                        edit: () => root.begin("period", Object.assign({account_id: account.modelData.id}, period))
                    }))
                    addLabel: root.tr("Add period")
                    onAddRequested: root.begin("period", {account_id: account.modelData.id, start: root.today})
                }
                Section {
                    title: root.tr("Bills")
                    entries: account.modelData.bills.map(bill => ({
                        id: bill.id, icon: "receipt_long", operation: "ai_bill_delete",
                        text: bill.plan + " · " + Ai.dateRange(bill.start, bill.end) + " · " + Ai.money(bill.amount_cents, bill.currency) + " · " + bill.payer,
                        edit: () => root.begin("bill", Object.assign({account_id: account.modelData.id}, bill))
                    }))
                    addLabel: root.tr("Add bill")
                    onAddRequested: root.begin("bill", {account_id: account.modelData.id})
                }
            }
        }
    }

    component Section: Column {
        id: section
        property string title
        property var entries: []
        property string addLabel
        signal addRequested()
        width: parent.width
        spacing: Theme.spacingXS
        Rectangle { width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.outline, 0.24) }
        RowLayout {
            width: parent.width
            StyledText { Layout.fillWidth: true; text: section.title; color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
            DButton { text: section.addLabel; iconName: "add"; variant: "text"; buttonHeight: Theme.buttonHeightXS; enabled: !root.busy; onClicked: section.addRequested() }
        }
        Repeater {
            model: section.entries
            RowLayout {
                id: entry
                required property var modelData
                width: section.width
                spacing: Theme.spacingS
                DIcon { name: entry.modelData.icon; size: Theme.iconSizeSmall; color: Theme.surfaceVariantText }
                StyledText { Layout.fillWidth: true; Layout.minimumWidth: 0; text: entry.modelData.text; textFormat: Text.PlainText; elide: Text.ElideRight }
                DActionButton { iconName: "edit"; tooltipText: root.tr("Edit"); Accessible.name: tooltipText; enabled: !root.busy; onClicked: entry.modelData.edit() }
                DActionButton {
                    iconName: "delete_outline"
                    tooltipText: root.tr("Delete")
                    Accessible.name: tooltipText
                    enabled: !root.busy
                    onClicked: root.remove(entry.modelData.operation, entry.modelData.id, entry.modelData.text,
                                           root.tr(entry.modelData.operation === "ai_bill_delete" ? "Deletes this bill." : "Deletes this period. Its activity becomes unassigned."))
                }
            }
        }
    }
}
