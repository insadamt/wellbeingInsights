// Adds, edits and deletes an account, the days an agent ran under it, or one of its bills. The helper checks again on
// saving, and its message (such as overlapping dates) shows beside the button. A bill may start from a published plan
// price; saved bills keep the amounts they were saved with. Depends on Sheet.qml, DateSpan.qml and AiFormat.js.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "Tone.js" as Tone

Sheet {
    id: root
    objectName: "aiAccountForm"
    property var controller: null
    property var listing: null
    property string today: ""
    property int firstDay: 1
    // "account", "period", "bill", or "delete" for whichever of them is open.
    property string step: "account"
    property string subject: "account"
    property var draft: ({})
    property string owner: "personal"
    property string accountId: ""
    property string agent: "codex"
    // A published plan, "own" for any other, or "" until one is chosen.
    property string planId: ""
    property string vatMode: ""
    property string filledPlan: ""
    property string pending: ""
    readonly property bool editing: !!draft?.id
    readonly property var accounts: listing?.accounts ?? []
    readonly property var account: accounts.find(item => item.id === accountId) ?? null
    readonly property int vatBp: listing?.vat_bp ?? 2000
    readonly property var preset: (listing?.presets ?? []).find(item => item.id === planId) ?? null
    // Plans of the agents this account is used for; before any is assigned, all of them.
    readonly property var presets: {
        const agents = (account?.periods ?? []).map(period => period.provider);
        return (listing?.presets ?? []).filter(item => agents.length === 0 || agents.includes(item.provider) || item.id === draft?.preset);
    }
    readonly property int entered: Ai.cents(amount.text)
    readonly property string currencyCode: currency.text.trim().toUpperCase()
    readonly property var breakdown: Ai.vat(entered, vatMode, vatBp)
    readonly property var payers: Array.from(new Set([account?.name ?? ""].concat(...accounts.map(item => item.bills.map(bill => bill.payer))))).filter(name => name !== "" && name !== payer.text.trim()).slice(0, 3)
    readonly property string missing: step === "delete" ? "" : step === "account" ? name.text.trim() === "" ? tr("Enter a name") : ""
        : step === "period" ? account === null ? tr("Choose an account") : dates.problem
        : planId === "" ? tr("Choose a plan") : plan.text.trim() === "" ? tr("Enter the plan's name") : dates.problem !== "" ? dates.problem : entered < 0 ? tr("Enter the amount")
        : !/^[A-Z]{3}$/.test(currencyCode) ? tr("Enter a currency, such as USD") : payer.text.trim() === "" ? tr("Enter who paid") : ""
    signal saved(string operation, var listing)
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    title: step === "delete" ? tr(({account: "Delete account", period: "Delete these days", bill: "Delete bill"})[subject])
        : step === "account" ? editing ? tr("Edit account") : tr("Add account") : step === "period" ? editing ? tr("Edit days") : tr("Assign days") : editing ? tr("Edit bill") : tr("Add bill")
    nested: step === "delete"
    danger: step === "delete"
    busy: pending !== ""
    primaryName: step === "delete" ? "aiDeleteConfirm" : "aiFormSave"
    primaryText: step === "delete" ? tr("Delete") : editing ? tr("Save") : step === "period" ? tr("Assign") : tr("Add")
    primaryEnabled: missing === ""
    hint: missing
    firstField: step === "account" ? name : step === "bill" && !editing ? presetChoice : null
    onReturned: { step = subject; error = ""; }

    function show(kind, value) {
        subject = kind;
        step = kind;
        draft = value ?? {};
        error = "";
        pending = "";
        accountId = kind === "account" ? "" : draft.account_id ?? accounts[0]?.id ?? "";
        name.text = draft.name ?? "";
        owner = draft.owner ?? "personal";
        agent = draft.provider ?? account?.periods[0]?.provider ?? "codex";
        planId = presets.some(item => item.id === draft.preset) ? draft.preset : draft.plan ? "own" : "";
        filledPlan = "";
        plan.text = draft.plan ?? "";
        vatMode = draft.tax_mode ?? "";
        // Reopens the amount as it was entered, so saving it unchanged stores the same values.
        amount.text = draft.amount_cents === undefined ? "" : ((draft.amount_cents - (draft.tax_mode === "added" ? draft.tax_cents : 0)) / 100).toFixed(2);
        currency.text = draft.currency ?? "USD";
        payer.text = draft.payer ?? "";
        if (kind !== "account") { dates.kind = kind; dates.begin(draft.start ?? today, draft.end ?? ""); }
        open();
    }
    // A plan fills its price; the plan's name is only replaced when it was empty or came from another plan.
    function choosePlan(id) {
        planId = id;
        if (vatMode !== "") vatMode = preset ? "added" : "included";
        if (preset === null) { if (plan.text === filledPlan) plan.text = ""; plan.forceActiveFocus(); return; }
        amount.text = (preset.amount_cents / 100).toFixed(2);
        currency.text = preset.currency;
        if (!editing) dates.choose(preset.billing === "year" ? "year" : "month");
        if (plan.text.trim() === "" || plan.text === filledPlan) { plan.text = preset.plan; filledPlan = preset.plan; }
    }
    function planLabel(item) { return item.plan + (item.formerly ? " (" + tr("was %1").arg(item.formerly) + ")" : "") + "  ·  " + Ai.money(item.amount_cents, item.currency); }

    onAccepted: {
        error = "";
        const same = editing ? {id: draft.id} : {};
        if (step === "delete") pending = controller.runAction("ai_" + subject + "_delete", "", subject === "account", {id: draft.id});
        else if (step === "account") pending = controller.runAction("ai_account_save", "", false, Object.assign(same, {name: name.text.trim(), owner: owner}));
        else if (step === "period") pending = controller.runAction("ai_period_save", "", false, Object.assign(same, {account_id: accountId, provider: agent, start: dates.start, end: dates.end || null}));
        else pending = controller.runAction("ai_bill_save", "", false, Object.assign(same, {account_id: accountId, plan: plan.text.trim(), start: dates.start, end: dates.end, amount_cents: entered,
            currency: currencyCode, payer: payer.text.trim(), preset: preset?.id ?? null, tax_mode: vatMode || null}));
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) { if (key === root.pending) { root.pending = ""; root.saved(operation, result); root.close(); } }
        function onActionFailed(operation, message, key) { if (key === root.pending) { root.pending = ""; root.error = message; } }
    }

    // ===== Account =====
    Field { id: name; objectName: "aiAccountName"; visible: root.step === "account"; labelText: root.tr("Name"); maximumLength: 80; enabled: !root.busy; onAccepted: root.submit() }
    SegmentedControl {
        objectName: "aiAccountOwner"
        width: parent.width
        fill: true
        visible: root.step === "account"
        options: [{value: "personal", label: root.tr("Personal"), icon: "person"}, {value: "company", label: root.tr("Company"), icon: "business"}, {value: "other", label: root.tr("Other"), icon: "category"}]
        value: root.owner
        onChosen: value => root.owner = value
    }
    // ===== Plan of a bill =====
    SelectField {
        id: presetChoice
        menuName: "aiBillPreset"
        visible: root.step === "bill"
        labelText: root.tr("Plan")
        enabled: !root.busy
        options: root.presets.map(item => ({value: item.id, label: root.planLabel(item), image: "image:" + Qt.resolvedUrl(Ai.agentLogo(item.provider))})).concat([{value: "own", label: root.tr("Another plan"), icon: "edit"}])
        value: root.planId
        onChosen: value => root.choosePlan(value)
    }
    Field { id: plan; objectName: "aiBillPlan"; visible: root.step === "bill" && (root.planId === "own" || root.preset !== null && plan.text !== root.preset.plan); labelText: root.tr("Plan name"); maximumLength: 80; enabled: !root.busy; onAccepted: root.submit() }
    // ===== Who used it =====
    SelectField {
        menuName: "aiPeriodAccount"
        visible: root.step === "period" && !root.draft?.account_id && root.accounts.length > 1
        labelText: root.tr("Account")
        enabled: !root.busy
        options: root.accounts.map(item => ({value: item.id, label: item.name}))
        value: root.accountId
        onChosen: value => root.accountId = value
    }
    SegmentedControl {
        objectName: "aiPeriodAgent"
        width: parent.width
        fill: true
        visible: root.step === "period"
        options: ["codex", "claude"].map(id => ({value: id, label: Ai.agentName(id), image: Qt.resolvedUrl(Ai.agentLogo(id))}))
        value: root.agent
        onChosen: value => root.agent = value
    }
    // ===== Days =====
    DateSpan { id: dates; visible: root.step === "period" || root.step === "bill"; width: parent.width; today: root.today; firstDay: root.firstDay; busy: root.busy; onAccepted: root.submit() }
    // ===== Amount =====
    Row {
        visible: root.step === "bill"
        width: parent.width
        spacing: Theme.spacingM
        Field {
            id: amount
            objectName: "aiBillAmount"
            width: (parent.width - parent.spacing) * 0.64
            labelText: root.tr(root.vatMode === "added" ? "Amount before VAT" : root.vatMode === "included" ? "Amount with VAT" : "Amount")
            placeholderText: "0.00"
            maximumLength: 14
            isError: text !== "" && root.entered < 0
            enabled: !root.busy
            onAccepted: root.submit()
        }
        Field { id: currency; objectName: "aiBillCurrency"; width: (parent.width - parent.spacing) * 0.36; labelText: root.tr("Currency"); placeholderText: "USD"; maximumLength: 3; isError: text !== "" && !/^[A-Za-z]{3}$/.test(text); enabled: !root.busy; onAccepted: root.submit() }
    }
    DToggle {
        objectName: "aiBillVat"
        visible: root.step === "bill"
        // The switch keeps its own inset; pulled out, its text and handle meet the edges of the fields.
        x: -Theme.spacingM
        width: parent.width + Theme.spacingM * 2
        text: root.tr(root.preset !== null ? "Add %1% VAT" : "Includes %1% VAT").arg(root.vatBp / 100)
        checked: root.vatMode !== ""
        enabled: !root.busy
        onToggled: value => root.vatMode = value ? root.preset !== null ? "added" : "included" : ""
    }
    FigureTable {
        objectName: "aiBillVatBreakdown"
        visible: root.step === "bill" && root.vatMode !== "" && root.entered >= 0
        width: parent.width
        widest: 1
        fair: false
        // The entered amount is above; only what follows from it is listed.
        figures: [root.vatMode === "added" ? null : {label: root.tr("Before VAT"), value: Ai.money(root.breakdown.base, root.currencyCode)}, {label: root.tr("VAT"), value: Ai.money(root.breakdown.tax, root.currencyCode)},
            root.vatMode === "added" ? {label: root.tr("Total"), value: Ai.money(root.breakdown.total, root.currencyCode)} : null].filter(figure => figure !== null)
    }
    Caption { visible: root.step === "bill" && root.preset !== null; width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; text: root.tr("List price of %1. Change it to match your receipt.").arg(Ai.dateLabel(root.preset?.verified ?? "")) }
    // ===== Payer =====
    Field { id: payer; objectName: "aiBillPayer"; visible: root.step === "bill"; labelText: root.tr("Paid by"); maximumLength: 80; enabled: !root.busy; onAccepted: root.submit() }
    Flow {
        objectName: "aiPayerSuggestions"
        visible: root.step === "bill" && root.payers.length > 0
        width: parent.width
        spacing: Theme.spacingXS
        Caption { height: Theme.buttonHeightXXS; verticalAlignment: Text.AlignVCenter; rightPadding: Theme.spacingXS; text: root.tr("Recent") }
        Repeater {
            model: root.payers
            DButton { required property string modelData; buttonHeight: Theme.buttonHeightXXS; minimumWidth: 0; horizontalPadding: Theme.spacingS; variant: "tonal"; text: modelData; enabled: !root.busy; onClicked: payer.text = modelData }
        }
    }
    // ===== Delete =====
    DButton { objectName: "aiFormDelete"; visible: root.editing && root.step !== "delete"; variant: "text"; textColor: Tone.increase(Theme); iconName: "delete"; text: root.tr(({account: "Delete account", period: "Delete these days", bill: "Delete bill"})[root.subject]); enabled: !root.busy; onClicked: { root.error = ""; root.step = "delete"; } }
    StyledText {
        horizontalAlignment: Text.AlignLeft
        objectName: "aiDeleteConfirmation"
        width: parent.width
        visible: root.step === "delete"
        textFormat: Text.PlainText
        text: root.subject === "account" ? root.tr("“%1”, its days and its bills will be deleted. The use itself is kept and becomes unassigned.").arg(root.draft?.name ?? "")
            : root.subject === "period" ? root.tr("%1 on these days becomes unassigned. The use itself is kept.").arg(Ai.agentName(root.draft?.provider ?? "")) : root.tr("The bill for “%1” will be deleted. The use itself is kept.").arg(root.draft?.plan ?? "")
    }
}
