// One manual AI account: name, owner and agents; its attributed usage and API value beside what was
// billed; then tables of activity periods and bills (each bill with the API value of its dates), newest
// first. A row opens its editor, its trailing icon deletes it, and "+" in a table header adds one. Editing and deleting go back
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
    readonly property var agents: periods.map(item => item.provider).filter((value, index, list) => list.indexOf(value) === index)
    readonly property var usage: account.usage ?? null
    // API value as a share of what was paid, only when every bill is in USD like the estimate.
    readonly property string valueShare: {
        const spent = account.spent ?? [];
        const low = usage?.cost?.low_micros ?? null;
        if (spent.length !== 1 || spent[0].currency !== "USD" || !spent[0].amount_cents || low === null) return "";
        return Ai.percent(low / 1e4 / spent[0].amount_cents) + " " + tr("of billed");
    }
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
        spacing: Theme.spacingL

        // ===== Header =====
        RowLayout {
            width: parent.width
            spacing: Theme.spacingM
            Rectangle {
                Layout.preferredWidth: 40; Layout.preferredHeight: 40
                radius: 20
                color: Theme.withAlpha(Theme.primary, 0.14)
                DIcon {
                    anchors.centerIn: parent
                    name: root.account.owner === "company" ? "business" : root.account.owner === "personal" ? "person" : "category"
                    size: Theme.iconSizeMedium
                    color: Theme.primary
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2
                StyledText {
                    Layout.fillWidth: true
                    text: root.account.name ?? ""
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: [root.tr(root.owners[root.account.owner] ?? "Other")].concat(root.agents.map(id => Ai.agentName(id))).join(" · ")
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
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

        // ===== Usage against price =====
        Grid {
            id: stats
            objectName: "aiAccountUsage"
            width: parent.width
            visible: root.usage !== null && root.periods.length > 0
            columns: width >= Theme.fontSizeMedium * 42 ? 4 : 2
            rowSpacing: Theme.spacingM
            columnSpacing: Theme.spacingM
            Repeater {
                model: [
                    {label: "Tokens", value: Ai.tokens(root.usage?.tokens), detail: ""},
                    {label: "Responses", value: Ai.count(root.usage?.responses), detail: ""},
                    {label: "API value", value: Ai.apiCost(root.usage?.cost) || "—", detail: root.valueShare},
                    {label: "Billed", value: root.billed || "—", detail: ""}
                ]
                Column {
                    id: stat
                    required property var modelData
                    width: (stats.width - (stats.columns - 1) * stats.columnSpacing) / stats.columns
                    spacing: 2
                    StyledText { text: root.tr(stat.modelData.label); color: Theme.withAlpha(Theme.surfaceText, 0.62); font.pixelSize: Theme.fontSizeSmall }
                    StyledText {
                        objectName: stat.modelData.label === "Billed" ? "aiAccountBilled" : ""
                        width: parent.width
                        text: stat.modelData.value
                        font.pixelSize: Theme.fontSizeXLarge
                        font.weight: Font.Normal
                        font.features: ({tnum: 1})
                        color: stat.modelData.value === "—" ? Theme.withAlpha(Theme.surfaceText, 0.62) : Theme.surfaceText
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }
                    StyledText {
                        visible: stat.modelData.detail !== ""
                        text: stat.modelData.detail
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.outline, 0.4) }

        // ===== Activity periods =====
        DataTable {
            width: parent.width
            rowsClickable: true
            trailingWidth: Theme.iconSize + Theme.spacingS
            headerAction: ({icon: "add", tip: root.tr("Add period"), objectName: "aiAddPeriod", enabled: !root.busy})
            onHeaderActionClicked: root.editRequested("period", {account_id: root.account.id, start: root.today})
            title: root.tr("Activity periods")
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

        // ===== Bills =====
        DataTable {
            width: parent.width
            rowsClickable: true
            trailingWidth: Theme.iconSize + Theme.spacingS
            headerAction: ({icon: "add", tip: root.tr("Add bill"), objectName: "aiAddBill", enabled: !root.busy})
            onHeaderActionClicked: {
                const last = root.bills[0];
                root.editRequested("bill", {account_id: root.account.id, start: root.today,
                                            currency: last?.currency ?? "USD", payer: last?.payer ?? ""});
            }
            title: root.tr("Bills")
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
