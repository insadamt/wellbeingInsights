// One form for a manual account, an activity period or a dated bill. Checks input before saving;
// the helper validates again and its message (for example an overlapping period) is shown here.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

DCard {
    id: root
    objectName: "aiAccountForm"
    property string kind: "account"
    property var draft: ({})
    property var accounts: []
    property bool busy: false
    property string error: ""
    signal saved(string operation, var payload)
    signal cancelled()
    readonly property bool editing: !!draft?.id
    readonly property string startError: kind !== "account" && !Ai.validDate(start.text.trim()) ? tr("Use YYYY-MM-DD") : ""
    readonly property string endError: {
        const text = end.text.trim();
        if (kind === "account" || (kind === "period" && text === "")) return "";
        if (!Ai.validDate(text)) return tr("Use YYYY-MM-DD");
        return !startError && text < start.text.trim() ? tr("Ends before it starts") : "";
    }
    readonly property bool valid: {
        if (kind === "account") return name.text.trim() !== "" && owner.currentValue !== "";
        if (startError || endError) return false;
        if (kind === "period") return accountChoice.currentValue !== "" && agent.currentValue !== "";
        return plan.text.trim() !== "" && payer.text.trim() !== "" && Ai.cents(amount.text) >= 0
            && /^[A-Z]{3}$/.test(currency.text.trim().toUpperCase());
    }
    color: Theme.surfaceContainerHigh
    border.color: Theme.withAlpha(Theme.outline, 0.32)
    implicitHeight: fields.implicitHeight + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function submit() {
        if (!valid || busy) return;
        const id = draft?.id ? {id: draft.id} : {};
        if (kind === "account")
            saved("ai_account_save", Object.assign(id, {name: name.text.trim(), owner: owner.currentValue}));
        else if (kind === "period")
            saved("ai_period_save", Object.assign(id, {account_id: accountChoice.currentValue, provider: agent.currentValue,
                                                       start: start.text.trim(), end: end.text.trim() || null}));
        else
            saved("ai_bill_save", Object.assign(id, {account_id: draft.account_id, plan: plan.text.trim(), start: start.text.trim(),
                                                     end: end.text.trim(), amount_cents: Ai.cents(amount.text),
                                                     currency: currency.text.trim().toUpperCase(), payer: payer.text.trim()}));
    }
    Component.onCompleted: (kind === "account" ? name : kind === "period" ? start : plan).forceActiveFocus()

    Column {
        id: fields
        width: parent.width
        spacing: Theme.spacingM
        StyledText {
            width: parent.width
            text: root.tr(({account: root.editing ? "Edit account" : "New account", period: root.editing ? "Edit activity period" : "Assign activity",
                            bill: root.editing ? "Edit bill" : "New bill"})[root.kind])
            font.weight: Theme.fontWeightMedium
            elide: Text.ElideRight
        }
        DTextField {
            id: name
            objectName: "aiAccountName"
            visible: root.kind === "account"
            width: parent.width
            labelText: root.tr("Account name")
            text: root.draft?.name ?? ""
            maximumLength: 80
            enabled: !root.busy
            onAccepted: root.submit()
        }
        DDropdown {
            id: owner
            objectName: "aiAccountOwner"
            visible: root.kind === "account"
            width: parent.width
            dropdownWidth: width
            text: root.tr("Owner")
            optionValues: ["personal", "company", "other"]
            options: [root.tr("Personal"), root.tr("Company"), root.tr("Other")]
            currentValue: root.draft?.owner ?? "personal"
            onValueChanged: value => currentValue = value
        }
        DDropdown {
            id: accountChoice
            objectName: "aiPeriodAccount"
            visible: root.kind === "period"
            width: parent.width
            dropdownWidth: width
            text: root.tr("Account")
            optionValues: root.accounts.map(item => item.id)
            options: root.accounts.map(item => item.name)
            currentValue: root.draft?.account_id ?? root.accounts[0]?.id ?? ""
            onValueChanged: value => currentValue = value
        }
        DDropdown {
            id: agent
            objectName: "aiPeriodAgent"
            visible: root.kind === "period"
            width: parent.width
            dropdownWidth: width
            text: root.tr("Agent")
            optionValues: ["codex", "claude"]
            options: [Ai.agentName("codex"), Ai.agentName("claude")]
            optionIcons: [Ai.agentIcon("codex"), Ai.agentIcon("claude")]
            currentValue: root.draft?.provider ?? "codex"
            onValueChanged: value => currentValue = value
        }
        DTextField {
            id: plan
            objectName: "aiBillPlan"
            visible: root.kind === "bill"
            width: parent.width
            labelText: root.tr("Plan")
            text: root.draft?.plan ?? ""
            maximumLength: 80
            enabled: !root.busy
            onAccepted: root.submit()
        }
        Row {
            visible: root.kind !== "account"
            width: parent.width
            spacing: Theme.spacingS
            DTextField {
                id: start
                objectName: "aiFormStart"
                width: (parent.width - parent.spacing) / 2
                labelText: root.tr("From")
                placeholderText: "YYYY-MM-DD"
                text: root.draft?.start ?? ""
                maximumLength: 10
                isError: text !== "" && root.startError !== ""
                supportingText: isError ? root.startError : ""
                enabled: !root.busy
                onAccepted: root.submit()
            }
            DTextField {
                id: end
                objectName: "aiFormEnd"
                width: (parent.width - parent.spacing) / 2
                labelText: root.tr(root.kind === "period" ? "Until (empty: ongoing)" : "Until")
                placeholderText: "YYYY-MM-DD"
                text: root.draft?.end ?? ""
                maximumLength: 10
                isError: text !== "" && root.endError !== ""
                supportingText: isError ? root.endError : ""
                enabled: !root.busy
                onAccepted: root.submit()
            }
        }
        Row {
            visible: root.kind === "bill"
            width: parent.width
            spacing: Theme.spacingS
            DTextField {
                id: amount
                objectName: "aiBillAmount"
                width: (parent.width - parent.spacing) * 0.62
                labelText: root.tr("Amount")
                placeholderText: "0.00"
                text: root.draft?.amount_cents !== undefined ? (root.draft.amount_cents / 100).toFixed(2) : ""
                maximumLength: 14
                isError: text !== "" && Ai.cents(text) < 0
                enabled: !root.busy
                onAccepted: root.submit()
            }
            DTextField {
                id: currency
                objectName: "aiBillCurrency"
                width: (parent.width - parent.spacing) * 0.38
                labelText: root.tr("Currency")
                placeholderText: "USD"
                text: root.draft?.currency ?? ""
                maximumLength: 3
                isError: text !== "" && !/^[A-Za-z]{3}$/.test(text)
                enabled: !root.busy
                onAccepted: root.submit()
            }
        }
        DTextField {
            id: payer
            objectName: "aiBillPayer"
            visible: root.kind === "bill"
            width: parent.width
            labelText: root.tr("Paid by")
            text: root.draft?.payer ?? ""
            maximumLength: 80
            enabled: !root.busy
            onAccepted: root.submit()
        }
        StyledText {
            width: parent.width
            visible: root.kind === "period"
            text: root.tr("Only this agent's activity on these days is counted for the account.")
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        StyledText {
            objectName: "aiFormError"
            width: parent.width
            visible: root.error !== ""
            text: root.error
            color: Theme.error
            wrapMode: Text.Wrap
        }
        Flow {
            width: parent.width
            spacing: Theme.spacingS
            DButton {
                objectName: "aiFormCancel"
                variant: "text"
                buttonHeight: Theme.buttonHeightXS
                text: root.tr("Cancel")
                enabled: !root.busy
                onClicked: root.cancelled()
            }
            DButton {
                objectName: "aiFormSave"
                variant: "filled"
                buttonHeight: Theme.buttonHeightXS
                iconName: "save"
                text: root.tr("Save")
                enabled: root.valid && !root.busy
                onClicked: root.submit()
            }
        }
    }
}
