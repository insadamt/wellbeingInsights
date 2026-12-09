// One AI account on its own page: a summary band of its API value against what was billed, then
// tables of its activity periods and bills (each bill with the API value of its dates), newest first.
// A row opens its editor, its trailing icon deletes it, and "+" in a table header adds one. Editing
// and deleting go back to AiAccounts through signals; this page never changes data itself.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Column {
    id: root
    objectName: "aiAccountDetail"
    property var account: ({})
    property string today: ""
    property bool busy: false
    signal editRequested(string kind, var draft)
    signal deleteRequested(string operation, string id, string title, string message)
    readonly property var periods: (account.periods ?? []).slice().sort((a, b) => b.start.localeCompare(a.start))
    readonly property var bills: (account.bills ?? []).slice().sort((a, b) => b.start.localeCompare(a.start))
    readonly property string billed: (account.spent ?? []).map(item => Ai.money(item.amount_cents, item.currency)).join(" · ")
    readonly property var usage: account.usage ?? null
    readonly property var share: Ai.valueShare(account)
    readonly property int activeDays: periods.reduce((sum, period) => sum + Ai.dayCount(period.start, period.end, today), 0)
    spacing: Theme.spacingM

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
    function edit() { editRequested("account", {id: account.id, name: account.name, owner: account.owner}); }
    function remove() {
        deleteRequested("ai_account_delete", account.id, account.name,
                        tr("Deletes the account, its activity periods and bills. Usage history is kept and becomes unassigned."));
    }

    SummaryBand {
        objectName: "aiAccountUsage"
        width: parent.width
        metric: "ai"
        period: "all"
        leadLabel: root.tr("API value")
        leadIcon: "payments"
        leadValue: Ai.apiCost(root.usage?.cost) || "—"
        comparisonText: root.share === null ? "" : Ai.percent(root.share) + " " + root.tr("of the") + " " + root.billed + " " + root.tr("billed")
        metrics: [
            {label: root.tr("Tokens"), value: Ai.tokens(root.usage?.tokens)},
            {label: root.tr("Responses"), value: Ai.count(root.usage?.responses)},
            {label: root.tr("Billed"), value: root.billed || "—", objectName: "aiAccountBilled"},
            {label: root.tr("Days active"), value: Ai.count(root.activeDays)}
        ]
    }

    // ===== Activity periods =====
    DCard {
        width: root.width
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: periodTable.implicitHeight + pad * 2
        DataTable {
            id: periodTable
            width: parent.width
            title: root.tr("Activity periods")
            rowsClickable: true
            trailingWidth: Theme.iconSize + Theme.spacingS
            headerAction: ({icon: "add", tip: root.tr("Add period"), objectName: "aiAddPeriod", enabled: !root.busy})
            onHeaderActionClicked: root.editRequested("period", {account_id: root.account.id, start: root.today})
            columns: [{label: ""}, {label: root.tr("From"), width: 7.5, priority: 1},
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
    }

    // ===== Bills =====
    DCard {
        width: root.width
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: billTable.implicitHeight + pad * 2
        DataTable {
            id: billTable
            width: parent.width
            title: root.tr("Bills")
            rowsClickable: true
            trailingWidth: Theme.iconSize + Theme.spacingS
            headerAction: ({icon: "add", tip: root.tr("Add bill"), objectName: "aiAddBill", enabled: !root.busy})
            onHeaderActionClicked: {
                const last = root.bills[0];
                root.editRequested("bill", {account_id: root.account.id, start: root.today,
                                            currency: last?.currency ?? "USD", payer: last?.payer ?? ""});
            }
            columns: [{label: ""}, {label: root.tr("Period"), width: 11.5, priority: 2},
                      {label: root.tr("Paid by"), width: 9.5, priority: 4}, {label: root.tr("API value"), width: 10.5, priority: 3},
                      {label: root.tr("Amount"), width: 7.5, priority: 1}]
            rows: root.bills.map(bill => ({
                id: bill.id, objectName: "aiBillRow", kind: "bill", operation: "ai_bill_delete",
                icon: "receipt_long", details: root.billDetails(bill), title: bill.plan,
                flag: bill.tax_cents === null || bill.tax_cents === undefined ? undefined
                    : {icon: "info", tip: root.tr("incl. VAT") + " " + Ai.money(bill.tax_cents, bill.currency)},
                draft: Object.assign({account_id: root.account.id}, bill),
                confirm: root.tr("Deletes this bill."),
                cells: [bill.plan, Ai.rangeLabel(bill.start, bill.end, ""), bill.payer, Ai.apiCost(bill.usage?.cost) || "—",
                        Ai.money(bill.amount_cents, bill.currency)],
                action: {icon: "delete_outline", tip: root.tr("Delete bill"), enabled: !root.busy}
            }))
            onRowClicked: row => root.editRequested(row.kind, row.draft)
            onActionClicked: row => root.deleteRequested(row.operation, row.id, row.title + " · " + row.details, row.confirm)
        }
    }
}
