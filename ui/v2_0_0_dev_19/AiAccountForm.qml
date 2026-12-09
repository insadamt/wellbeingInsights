// One form for a manual account, an activity period or a dated bill. Checks input before saving;
// the helper validates again and its message (for example an overlapping period) is shown here.
// A bill can start from a plan preset of the account's agents (an editable USD web list price) and
// record optional 20% VAT: added to a preset price, or taken out of a custom amount that already
// includes it. Saved bills reopen with their stored amounts; nothing is repriced or renamed.
// Dates come from AiDateRange (typed or picked); a preset also fills the end of its billing cycle,
// and payers already used on bills are offered as one-click suggestions.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

DCard {
    id: root
    objectName: "aiAccountForm"
    property string kind: "account"
    property var draft: ({})
    property var accounts: []
    property var presets: []
    property string today: ""
    property int vatBp: 2000
    property bool busy: false
    property string error: ""
    signal saved(string operation, var payload)
    signal cancelled()
    readonly property bool editing: !!draft?.id
    readonly property var providers: (accounts.find(item => item.id === draft?.account_id)?.periods ?? []).map(item => item.provider)
    readonly property var presetChoices: presets.filter(item => providers.length === 0 || providers.includes(item.provider) || item.id === draft?.preset)
    readonly property var preset: presets.find(item => item.id === presetChoice.currentValue) ?? null
    property string vatMode: draft?.tax_mode ?? ""
    property string autoPlan: ""
    readonly property int entered: Ai.cents(amount.text)
    readonly property var breakdown: Ai.vat(entered, vatMode, vatBp)
    readonly property string vatLabel: (vatBp / 100) + "%"
    readonly property string currencyCode: currency.text.trim().toUpperCase()
    // Payers already named on bills, the account's own name first, for one-click entry.
    readonly property var payerSuggestions: {
        const own = accounts.find(item => item.id === draft?.account_id);
        const names = (own ? [own.name] : []).concat(...accounts.map(item => item.bills.map(bill => bill.payer)));
        return names.filter((value, index) => value && names.indexOf(value) === index).slice(0, 4);
    }
    readonly property bool valid: {
        if (kind === "account") return name.text.trim() !== "" && owner.currentValue !== "";
        if (!dates.valid) return false;
        if (kind === "period") return accountChoice.currentValue !== "" && agent.currentValue !== "";
        return plan.text.trim() !== "" && payer.text.trim() !== "" && Ai.cents(amount.text) >= 0
            && /^[A-Z]{3}$/.test(currency.text.trim().toUpperCase());
    }
    color: Theme.surfaceContainerHigh
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: fields.implicitHeight + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function submit() {
        if (!valid || busy) return;
        const id = draft?.id ? {id: draft.id} : {};
        if (kind === "account")
            saved("ai_account_save", Object.assign(id, {name: name.text.trim(), owner: owner.currentValue}));
        else if (kind === "period")
            saved("ai_period_save", Object.assign(id, {account_id: accountChoice.currentValue, provider: agent.currentValue,
                                                       start: dates.startText, end: dates.endText || null}));
        else
            saved("ai_bill_save", Object.assign(id, {account_id: draft.account_id, plan: plan.text.trim(), start: dates.startText,
                                                     end: dates.endText, amount_cents: entered,
                                                     currency: currency.text.trim().toUpperCase(), payer: payer.text.trim(),
                                                     preset: presetChoice.currentValue || null, tax_mode: vatMode || null}));
    }
    function presetLabel(item) {
        return item.plan + (item.formerly ? " (" + tr("formerly") + " " + item.formerly + ")" : "") + " · "
            + Ai.money(item.amount_cents, item.currency) + " / " + tr(item.billing === "year" ? "year" : "month");
    }
    // A preset fills the price and currency; it fills the plan name only if the name was empty or
    // came from another preset, so a typed or saved name (such as "Max 20x") is never replaced.
    function applyPreset(value) {
        if (vatMode !== "") vatMode = value !== "" ? "added" : "included";
        const item = presets.find(entry => entry.id === value);
        if (!item) return;
        amount.text = (item.amount_cents / 100).toFixed(2);
        currency.text = item.currency;
        if (!editing) dates.followCycle(item.billing === "year" ? 12 : 1);
        if (plan.text.trim() === "" || plan.text === autoPlan) {
            plan.text = item.plan;
            autoPlan = item.plan;
        }
    }
    function handleEscape() { return dates.handleEscape(); }
    Component.onCompleted: (kind === "account" ? name : kind === "period" ? accountChoice : plan).forceActiveFocus()

    Column {
        id: fields
        width: parent.width
        spacing: Theme.spacingM
        RowLayout {
            width: parent.width
            spacing: Theme.spacingS
            DIcon {
                name: ({account: "manage_accounts", period: "date_range", bill: "receipt_long"})[root.kind]
                size: Theme.iconSizeMedium
                color: Theme.primary
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.tr(({account: root.editing ? "Edit account" : "New account", period: root.editing ? "Edit activity period" : "Assign activity",
                                bill: root.editing ? "Edit bill" : "New bill"})[root.kind])
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            DActionButton {
                iconName: "close"
                tooltipText: root.tr("Cancel")
                Accessible.name: tooltipText
                enabled: !root.busy
                onClicked: root.cancelled()
            }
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
        DDropdown {
            id: presetChoice
            objectName: "aiBillPreset"
            visible: root.kind === "bill"
            width: parent.width
            dropdownWidth: width
            text: root.tr("Plan price")
            optionValues: [""].concat(root.presetChoices.map(item => item.id))
            options: [root.tr("Custom amount")].concat(root.presetChoices.map(item => root.presetLabel(item)))
            currentValue: root.presets.some(item => item.id === root.draft?.preset) ? root.draft.preset : ""
            onValueChanged: value => { currentValue = value; root.applyPreset(value); }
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
        AiDateRange {
            id: dates
            visible: root.kind !== "account"
            width: parent.width
            kind: root.kind === "bill" ? "bill" : "period"
            today: root.today
            initialStart: root.draft?.start ?? ""
            initialEnd: root.draft?.end ?? ""
            busy: root.busy
            onAccepted: root.submit()
        }
        Row {
            visible: root.kind === "bill"
            width: parent.width
            spacing: Theme.spacingS
            DTextField {
                id: amount
                objectName: "aiBillAmount"
                width: (parent.width - parent.spacing) * 0.62
                labelText: root.tr(root.vatMode === "added" ? "Price before VAT" : root.vatMode === "included" ? "Amount incl. VAT" : "Amount")
                placeholderText: "0.00"
                // Reopens the amount as it was entered, so saving unchanged gives the same stored values.
                text: root.draft?.amount_cents !== undefined
                    ? ((root.draft.amount_cents - (root.draft.tax_mode === "added" ? root.draft.tax_cents : 0)) / 100).toFixed(2) : ""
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
        DToggle {
            objectName: "aiBillVat"
            visible: root.kind === "bill"
            width: parent.width
            text: (root.vatMode || (presetChoice.currentValue !== "" ? "added" : "included")) === "added"
                ? root.tr("Add") + " " + root.vatLabel + " " + root.tr("VAT") : root.tr("Amount includes") + " " + root.vatLabel + " " + root.tr("VAT")
            checked: root.vatMode !== ""
            enabled: !root.busy
            onToggled: value => root.vatMode = value ? (presetChoice.currentValue !== "" ? "added" : "included") : ""
        }
        StyledText {
            objectName: "aiBillVatBreakdown"
            width: parent.width
            visible: root.kind === "bill" && root.vatMode !== "" && root.entered >= 0
            text: root.tr("Before VAT") + " " + Ai.money(root.breakdown.base, root.currencyCode) + " · " + root.tr("VAT") + " " + root.vatLabel + " "
                + Ai.money(root.breakdown.tax, root.currencyCode) + " · " + root.tr("Total") + " " + Ai.money(root.breakdown.total, root.currencyCode)
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        StyledText {
            width: parent.width
            visible: root.kind === "bill" && root.preset !== null
            text: root.tr("USD web list price checked") + " " + (root.preset?.verified ?? "") + "; " + root.tr("edit it to match your receipt.")
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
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
        Flow {
            objectName: "aiPayerSuggestions"
            visible: root.kind === "bill" && root.payerSuggestions.some(value => value !== payer.text.trim())
            width: parent.width
            spacing: Theme.spacingXS
            Repeater {
                model: root.payerSuggestions
                DButton {
                    required property string modelData
                    visible: modelData !== payer.text.trim()
                    buttonHeight: Theme.buttonHeightXS
                    variant: "tonal"
                    iconName: "person"
                    text: modelData
                    enabled: !root.busy
                    onClicked: payer.text = modelData
                }
            }
        }
        StyledText {
            width: parent.width
            visible: root.kind === "period"
            text: root.tr("Only this agent's activity on these days is counted for the account.")
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
        RowLayout {
            width: parent.width
            spacing: Theme.spacingS
            Item { Layout.fillWidth: true }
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
