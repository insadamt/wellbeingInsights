// Accounts with what they used, what that would cost and what was billed, plus days no account covers yet. One
// account opens with its activity periods and bills. Editing happens in AiAccountSheet; usage itself never changes.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "AiMeasures.js" as Measures

Column {
    id: root
    objectName: "aiAccounts"
    property var listing: null
    property string openId: ""
    property string today: ""
    readonly property var accounts: listing?.accounts ?? []
    readonly property var unassigned: listing?.unassigned ?? []
    readonly property var account: accounts.find(item => item.id === openId) ?? null
    readonly property var periods: (account?.periods ?? []).slice().sort((a, b) => b.start.localeCompare(a.start))
    readonly property var bills: (account?.bills ?? []).slice().sort((a, b) => b.start.localeCompare(a.start))
    readonly property string billed: Ai.billed(account?.bills)
    // The bills that can be weighed against recorded use; older ones paid for use nobody recorded.
    function covers(item) { return Ai.coveredBills(item).length < (item.bills ?? []).length; }
    function weighedAgainst(item) {
        const sum = Ai.billed(Ai.coveredBills(item));
        return covers(item) ? tr("the %1 billed since %2").arg(sum).arg(Ai.dateLabel(item.recorded_since ?? "")) : tr("the %1 billed").arg(sum);
    }
    readonly property var share: account ? Ai.valueShare(account) : null
    // What to edit ("account", "period" or "bill") and the values its sheet starts with.
    signal editRequested(string kind, var draft)
    signal accountRequested(string id)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function times(value) { return value >= 2 ? Number(value).toLocaleString(Qt.locale(), "f", value >= 10 ? 0 : 1) + "×" : Ai.percent(value); }
    // A new bill repeats the last one from the day after it ended, so a renewal is one click.
    function nextBill() {
        const last = bills[0];
        if (!last) return {account_id: account.id, start: today};
        const start = Ai.shiftDays(last.end, 1), yearly = last.end === Ai.cycleEnd(last.start, 12);
        return Object.assign({}, last, {id: undefined, account_id: account.id, start: start, end: yearly ? Ai.cycleEnd(start, 12) : ""});
    }
    function isActive(period) { return period.start <= today && (!period.end || period.end >= today); }

    // ===== All accounts =====
    Column {
        objectName: "aiAccountList"
        width: parent.width
        visible: root.account === null && (root.accounts.length > 0 || root.listing === null)
        DataTable {
            width: parent.width
            loading: root.listing === null
            placeholders: 2
            opens: true
            columns: [{label: root.tr("Account")}, {label: root.tr("Agents"), width: 9, priority: 4, align: "left"}, {label: root.tr("Tokens"), width: 5, priority: 2}, {label: root.tr("API cost"), width: 8.5}, {label: root.tr("Billed"), width: 8, priority: 1}, {label: root.tr("× billed"), width: 4.4, priority: 3}]
            rows: root.accounts.map(item => {
                const share = Ai.valueShare(item), agents = Array.from(new Set((item.periods ?? []).map(period => period.provider)));
                return {id: item.id, objectName: "aiAccountRow", note: share !== null && covers(item) ? times(share) + " " + weighedAgainst(item) : "", icon: item.owner === "company" ? "business" : item.owner === "personal" ? "person" : "category",
                    cells: [item.name, agents.length ? agents.map(id => Ai.agentName(id)).join(", ") : "—", {text: Ai.tokens(item.usage?.tokens), value: item.usage?.tokens}, {text: Ai.costCell(item.usage?.cost), value: item.usage?.cost?.low_micros}, {text: Ai.billed(item.bills) || "—", value: item.spent?.[0]?.amount_cents}, {text: share === null ? "—" : root.times(share), value: share}]};
            })
            onRowClicked: row => root.accountRequested(row.id)
        }
    }
    EmptyState { objectName: "aiNoAccounts"; width: parent.width; visible: root.listing !== null && root.accounts.length === 0; iconName: "manage_accounts"; text: root.tr("Add the accounts you use, and what they cost, to see what each one is worth."); actionName: "aiEmptyAddAccount"; actionText: root.tr("Add account"); onActivated: root.editRequested("account", {}) }
    Column {
        objectName: "aiUnassigned"
        width: parent.width
        visible: root.account === null && root.unassigned.length > 0
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Not assigned"); note: root.accounts.length ? root.tr("Days with AI use that no account covers. Choose one to assign it.") : root.tr("Add an account to assign these days.") }
        DataTable {
            width: parent.width
            opens: root.accounts.length > 0
            columns: [{label: root.tr("Agent")}, {label: root.tr("Days"), width: 14, priority: 1}, {label: root.tr("Responses"), width: 6}]
            rows: root.unassigned.map((gap, index) => ({id: String(index), gap: gap, objectName: "aiUnassignedRow", logo: Ai.agentLogo(gap.provider), icon: Ai.agentIcon(gap.provider), cells: [Ai.agentName(gap.provider), {text: Ai.rangeLabel(gap.start, gap.end, root.tr("now")), value: gap.start}, {text: Ai.count(gap.responses), value: gap.responses}]}))
            onRowClicked: row => root.editRequested("period", {provider: row.gap.provider, start: row.gap.start, end: row.gap.end})
        }
    }

    // ===== One account =====
    Column {
        objectName: "aiAccountDetail"
        width: parent.width
        visible: root.account !== null
        spacing: Theme.spacingXL
        Headline {
            objectName: "aiAccountUsage"
            width: parent.width
            period: "all"
            label: root.tr("API cost of all use")
            value: Measures.cost(root.account?.usage?.cost)
            number: root.account?.usage?.cost?.low_micros ?? 0
            comparison: root.share === null ? "" : root.share >= 2 ? root.times(root.share) + " " + root.weighedAgainst(root.account) : root.tr("%1 of %2").arg(root.times(root.share)).arg(root.weighedAgainst(root.account))
            stats: [
                {label: root.tr("Tokens"), value: Ai.tokens(root.account?.usage?.tokens)},
                {label: root.tr("Responses"), value: Ai.count(root.account?.usage?.responses)},
                {label: root.tr("Billed"), value: root.billed || "—", objectName: "aiAccountBilled"},
                {label: root.tr("Days"), value: Ai.count(root.periods.reduce((sum, period) => sum + Ai.dayCount(period.start, period.end, root.today), 0))}
            ]
        }
        Column {
            width: parent.width
            spacing: Theme.spacingXS
            SectionTitle {
                width: parent.width
                title: root.tr("Agents")
                note: root.tr("The days on which an agent ran under this account. Use on these days counts here.")
                LinkButton { objectName: "aiAddPeriod"; iconName: "add"; iconSize: Theme.iconSizeSmall; text: root.tr("Add"); onClicked: root.editRequested("period", {account_id: root.account.id, start: root.today}) }
            }
            DataTable {
                width: parent.width
                opens: true
                columns: [{label: root.tr("Agent")}, {label: root.tr("From"), width: 7.5, priority: 1}, {label: root.tr("To"), width: 7.5, priority: 2}, {label: root.tr("Days"), width: 4}]
                rows: root.periods.map(period => ({id: period.id, objectName: "aiPeriodRow", logo: Ai.agentLogo(period.provider), icon: Ai.agentIcon(period.provider), live: root.isActive(period), draft: Object.assign({account_id: root.account.id}, period),
                    cells: [Ai.agentName(period.provider), {text: Ai.dateLabel(period.start), value: period.start}, {text: period.end ? Ai.dateLabel(period.end) : root.tr("Ongoing"), value: period.end ?? "9999"}, {text: Ai.count(Ai.dayCount(period.start, period.end, root.today)), value: Ai.dayCount(period.start, period.end, root.today)}]}))
                onRowClicked: row => root.editRequested("period", row.draft)
            }
            Caption { visible: root.periods.length === 0; text: root.tr("No agent is assigned yet") }
        }
        Column {
            width: parent.width
            spacing: Theme.spacingXS
            SectionTitle {
                width: parent.width
                title: root.tr("Bills")
                LinkButton {
                    objectName: "aiAddBill"
                    iconName: "add"
                    iconSize: Theme.iconSizeSmall
                    text: root.tr("Add")
                    onClicked: root.editRequested("bill", root.nextBill())
                }
            }
            DataTable {
                width: parent.width
                opens: true
                columns: [{label: root.tr("Plan")}, {label: root.tr("Paid by"), width: 9, priority: 4, align: "left"}, {label: root.tr("For"), width: 12, priority: 2}, {label: root.tr("API cost"), width: 8.5, priority: 3}, {label: root.tr("Amount"), width: 7.5, priority: 1}]
                rows: root.bills.map(bill => ({id: bill.id, objectName: "aiBillRow", icon: "receipt_long", draft: Object.assign({account_id: root.account.id}, bill),
                    note: bill.tax_cents === null || bill.tax_cents === undefined ? "" : root.tr("Includes %1 VAT").arg(Ai.money(bill.tax_cents, bill.currency)),
                    cells: [bill.plan, bill.payer, {text: Ai.rangeLabel(bill.start, bill.end, ""), value: bill.start}, {text: Ai.costCell(bill.usage?.cost), value: bill.usage?.cost?.low_micros}, {text: Ai.money(bill.amount_cents, bill.currency), value: bill.amount_cents}]}))
                onRowClicked: row => root.editRequested("bill", row.draft)
            }
            Caption { visible: root.bills.length === 0; text: root.tr("No bill has been added") }
        }
    }
}
