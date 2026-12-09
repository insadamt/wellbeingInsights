// One manual AI account: who owns it, which agents it covers, what was billed, then its activity
// periods and bills, newest first, with readable dates. Editing and deleting go back to AiAccounts
// through signals; this card never changes data itself. Depends on AiPill.qml and AiFormat.js.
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
    readonly property var agents: periods.map(item => item.provider).filter((value, index, list) => list.indexOf(value) === index)
    readonly property bool active: periods.some(item => isCurrent(item))
    readonly property string billed: (account.spent ?? []).map(item => Ai.money(item.amount_cents, item.currency)).join(" · ")
    color: Theme.surfaceContainerHigh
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
                Layout.preferredWidth: 40; Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignTop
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
                spacing: Theme.spacingXS
                StyledText {
                    Layout.fillWidth: true
                    text: root.account.name ?? ""
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXS
                    AiPill { text: root.tr(root.owners[root.account.owner] ?? "Other") }
                    Repeater {
                        model: root.agents
                        AiPill {
                            required property string modelData
                            iconName: Ai.agentIcon(modelData)
                            text: Ai.agentName(modelData)
                        }
                    }
                    AiPill { objectName: "aiAccountActive"; visible: root.active; accent: true; iconName: "fiber_manual_record"; text: root.tr("Active") }
                }
            }
            ColumnLayout {
                visible: root.billed !== ""
                Layout.alignment: Qt.AlignTop
                spacing: 0
                StyledText {
                    objectName: "aiAccountBilled"
                    Layout.alignment: Qt.AlignRight
                    text: root.billed
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                }
                StyledText {
                    Layout.alignment: Qt.AlignRight
                    text: root.tr("billed in total")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
            DActionButton {
                objectName: "aiAccountEdit"
                Layout.alignment: Qt.AlignTop
                iconName: "edit"
                tooltipText: root.tr("Edit account")
                Accessible.name: tooltipText
                enabled: !root.busy
                onClicked: root.editRequested("account", {id: root.account.id, name: root.account.name, owner: root.account.owner})
            }
            DActionButton {
                objectName: "aiAccountDelete"
                Layout.alignment: Qt.AlignTop
                iconName: "delete_outline"
                tooltipText: root.tr("Delete account")
                Accessible.name: tooltipText
                enabled: !root.busy
                onClicked: root.deleteRequested("ai_account_delete", root.account.id, root.account.name,
                                                root.tr("Deletes the account, its activity periods and bills. Usage history is kept and becomes unassigned."))
            }
        }

        // ===== Activity periods =====
        Section {
            title: root.tr("Activity periods")
            icon: "date_range"
            addLabel: root.tr("Add period")
            emptyText: root.tr("No periods yet. Usage counts for this account only on the days you assign.")
            entries: root.periods.map(period => ({
                id: period.id, objectName: "aiPeriodRow", operation: "ai_period_delete",
                icon: Ai.agentIcon(period.provider), title: Ai.agentName(period.provider), details: root.periodText(period),
                current: root.isCurrent(period), amount: "",
                draft: Object.assign({account_id: root.account.id}, period), kind: "period",
                confirm: root.tr("Deletes this period. Its activity becomes unassigned.")
            }))
            onAddRequested: root.editRequested("period", {account_id: root.account.id, start: root.today})
        }

        // ===== Bills =====
        Section {
            title: root.tr("Bills")
            icon: "receipt_long"
            addLabel: root.tr("Add bill")
            emptyText: root.tr("No bills yet. Bills record what was paid; they never change usage.")
            entries: root.bills.map(bill => ({
                id: bill.id, objectName: "aiBillRow", operation: "ai_bill_delete",
                icon: "receipt_long", title: bill.plan, details: root.billDetails(bill), current: false,
                amount: Ai.money(bill.amount_cents, bill.currency),
                draft: Object.assign({account_id: root.account.id}, bill), kind: "bill",
                confirm: root.tr("Deletes this bill.")
            }))
            onAddRequested: {
                const last = root.bills[0];
                root.editRequested("bill", {account_id: root.account.id, start: root.today,
                                            currency: last?.currency ?? "USD", payer: last?.payer ?? ""});
            }
        }
    }

    component Section: Column {
        id: section
        property string title
        property string icon
        property string addLabel
        property string emptyText
        property var entries: []
        signal addRequested()
        width: parent.width
        spacing: Theme.spacingXS
        Rectangle { width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.outline, 0.24) }
        RowLayout {
            width: parent.width
            spacing: Theme.spacingS
            StyledText {
                Layout.fillWidth: true
                text: section.title + (section.entries.length > 0 ? " · " + section.entries.length : "")
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            DButton { text: section.addLabel; iconName: "add"; variant: "text"; buttonHeight: Theme.buttonHeightXS; enabled: !root.busy; onClicked: section.addRequested() }
        }
        StyledText {
            width: parent.width
            visible: section.entries.length === 0
            text: section.emptyText
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        Repeater {
            model: section.entries
            RowLayout {
                id: entry
                required property var modelData
                readonly property string details: modelData.details
                objectName: modelData.objectName
                width: section.width
                spacing: Theme.spacingS
                Rectangle {
                    Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    radius: Math.min(Theme.cornerRadius, 8)
                    color: Theme.withAlpha(Theme.surfaceText, 0.08)
                    DIcon { anchors.centerIn: parent; name: entry.modelData.icon; size: Theme.iconSizeSmall; color: Theme.surfaceText }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spacingS
                        StyledText { Layout.minimumWidth: 0; Layout.fillWidth: !entry.modelData.current; text: entry.modelData.title; textFormat: Text.PlainText; elide: Text.ElideRight }
                        AiPill { visible: entry.modelData.current; accent: true; text: root.tr("Active") }
                        Item { visible: entry.modelData.current; Layout.fillWidth: true }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: entry.details
                        textFormat: Text.PlainText
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }
                StyledText {
                    visible: entry.modelData.amount !== ""
                    text: entry.modelData.amount
                    font.weight: Theme.fontWeightMedium
                }
                DActionButton {
                    iconName: "edit"
                    tooltipText: root.tr("Edit")
                    Accessible.name: tooltipText
                    enabled: !root.busy
                    onClicked: root.editRequested(entry.modelData.kind, entry.modelData.draft)
                }
                DActionButton {
                    iconName: "delete_outline"
                    tooltipText: root.tr("Delete")
                    Accessible.name: tooltipText
                    enabled: !root.busy
                    onClicked: root.deleteRequested(entry.modelData.operation, entry.modelData.id,
                                                    entry.modelData.title + " · " + entry.details, entry.modelData.confirm)
                }
            }
        }
    }
}
