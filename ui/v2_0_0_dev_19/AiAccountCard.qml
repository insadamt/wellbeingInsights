// One manual AI account: name, owner and billed total, then tables of its activity periods and bills,
// newest first; a row opens its editor and its trailing icon deletes it. Editing and deleting go back
// to AiAccounts through signals; this card never changes data itself. Depends on DataTable.qml.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

DCard {
    id: root
    objectName: "aiAccountCard"
    property var account: ({})
    property string today: ""
    property bool busy: false
    signal editRequested(string kind, var draft)
    signal deleteRequested(string operation, string id, string title, string message)
    readonly property var owners: ({personal: "Personal", company: "Company", other: "Other"})
    readonly property var periods: (account.periods ?? []).slice().sort((a, b) => b.start.localeCompare(a.start))
    readonly property var bills: (account.bills ?? []).slice().sort((a, b) => b.start.localeCompare(a.start))
    readonly property string billed: (account.spent ?? []).map(item => Ai.money(item.amount_cents, item.currency)).join(" · ")
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: body.implicitHeight + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function isCurrent(period) { return period.start <= today && (!period.end || period.end >= today); }
    function periodText(period) {
        const days = Ai.dayCount(period.start, period.end, today);
        const range = Ai.rangeLabel(period.start, period.end, tr("ongoing"));
        return days > 0 ? range + " · " + days + " " + tr(days === 1 ? "day" : "days") : range;
    }
    function billDetails(bill) {
        return [Ai.rangeLabel(bill.start, bill.end, ""), tr("Paid by") + " " + bill.payer,
                bill.tax_cents === null || bill.tax_cents === undefined ? "" : tr("incl. VAT") + " " + Ai.money(bill.tax_cents, bill.currency)]
            .filter(part => part !== "").join(" · ");
    }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingM

        // ===== Header =====
        RowLayout {
            width: parent.width
            spacing: Theme.spacingM
            Rectangle {
                Layout.preferredWidth: 36; Layout.preferredHeight: 36
                radius: 18
                color: Theme.withAlpha(Theme.surfaceText, 0.08)
                DIcon {
                    anchors.centerIn: parent
                    name: root.account.owner === "company" ? "business" : root.account.owner === "personal" ? "person" : "category"
                    size: Theme.iconSizeSmall + 2
                    color: Theme.surfaceText
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    text: root.account.name ?? ""
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                StyledText {
                    text: root.tr(root.owners[root.account.owner] ?? "Other")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
            ColumnLayout {
                visible: root.billed !== ""
                spacing: 0
                StyledText {
                    objectName: "aiAccountBilled"
                    Layout.alignment: Qt.AlignRight
                    text: root.billed
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                    font.features: ({tnum: 1})
                }
                StyledText {
                    Layout.alignment: Qt.AlignRight
                    text: root.tr("Billed")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
            DActionButton {
                objectName: "aiAccountEdit"
                iconName: "edit"
                tooltipText: root.tr("Edit account")
                Accessible.name: tooltipText
                enabled: !root.busy
                onClicked: root.editRequested("account", {id: root.account.id, name: root.account.name, owner: root.account.owner})
            }
            DActionButton {
                objectName: "aiAccountDelete"
                iconName: "delete_outline"
                tooltipText: root.tr("Delete account")
                Accessible.name: tooltipText
                enabled: !root.busy
                onClicked: root.deleteRequested("ai_account_delete", root.account.id, root.account.name,
                                                root.tr("Deletes the account, its activity periods and bills. Usage history is kept and becomes unassigned."))
            }
        }

        // ===== Activity periods =====
        DataTable {
            width: parent.width
            visible: root.periods.length > 0
            rowsClickable: true
            trailingWidth: Theme.iconSize + Theme.spacingS
            columns: [{label: root.tr("Activity periods")}, {label: root.tr("From"), width: 7.5, priority: 1},
                      {label: root.tr("To"), width: 7.5, priority: 2}, {label: root.tr("Days"), width: 4}]
            rows: root.periods.map(period => ({
                id: period.id, objectName: "aiPeriodRow", kind: "period", operation: "ai_period_delete",
                icon: Ai.agentIcon(period.provider), tag: root.isCurrent(period) ? root.tr("Active") : "",
                details: root.periodText(period), title: Ai.agentName(period.provider),
                draft: Object.assign({account_id: root.account.id}, period),
                confirm: root.tr("Deletes this period. Its activity becomes unassigned."),
                cells: [Ai.agentName(period.provider), Ai.dateLabel(period.start), period.end ? Ai.dateLabel(period.end) : root.tr("Ongoing"),
                        Ai.count(Ai.dayCount(period.start, period.end, root.today))],
                action: {icon: "delete_outline", tip: root.tr("Delete period"), enabled: !root.busy}
            }))
            onRowClicked: row => root.editRequested(row.kind, row.draft)
            onActionClicked: row => root.deleteRequested(row.operation, row.id, row.title + " · " + row.details, row.confirm)
        }

        // ===== Bills =====
        DataTable {
            width: parent.width
            visible: root.bills.length > 0
            rowsClickable: true
            trailingWidth: Theme.iconSize + Theme.spacingS
            columns: [{label: root.tr("Bills")}, {label: root.tr("Period"), width: 12, priority: 1},
                      {label: root.tr("Paid by"), width: 7, priority: 2}, {label: root.tr("Amount"), width: 7}]
            rows: root.bills.map(bill => ({
                id: bill.id, objectName: "aiBillRow", kind: "bill", operation: "ai_bill_delete",
                icon: "receipt_long", details: root.billDetails(bill), title: bill.plan,
                flag: bill.tax_cents === null || bill.tax_cents === undefined ? undefined
                    : {icon: "info", tip: root.tr("incl. VAT") + " " + Ai.money(bill.tax_cents, bill.currency)},
                draft: Object.assign({account_id: root.account.id}, bill),
                confirm: root.tr("Deletes this bill."),
                cells: [bill.plan, Ai.rangeLabel(bill.start, bill.end, ""), bill.payer, Ai.money(bill.amount_cents, bill.currency)],
                action: {icon: "delete_outline", tip: root.tr("Delete bill"), enabled: !root.busy}
            }))
            onRowClicked: row => root.editRequested(row.kind, row.draft)
            onActionClicked: row => root.deleteRequested(row.operation, row.id, row.title + " · " + row.details, row.confirm)
        }

        Row {
            spacing: Theme.spacingS
            DButton {
                objectName: "aiAddPeriod"
                text: root.tr("Period")
                iconName: "add"
                variant: "tonal"
                buttonHeight: Theme.buttonHeightXS
                enabled: !root.busy
                onClicked: root.editRequested("period", {account_id: root.account.id, start: root.today})
            }
            DButton {
                objectName: "aiAddBill"
                text: root.tr("Bill")
                iconName: "add"
                variant: "tonal"
                buttonHeight: Theme.buttonHeightXS
                enabled: !root.busy
                onClicked: {
                    const last = root.bills[0];
                    root.editRequested("bill", {account_id: root.account.id, start: root.today,
                                                currency: last?.currency ?? "USD", payer: last?.payer ?? ""});
                }
            }
        }
    }
}
