// The AI pages behind one report request: usage, agents, models and accounts, narrowed by agent and account together.
// Depends on ai_query, ai_accounts and the background log reader.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Page {
    id: root
    objectName: "digitalActivityAiPage"
    property string section: "aiOverview"
    property string provider: ""
    property string account: ""
    // {provider, model} of the open model, and the id of the open account.
    property var model: null
    property string accountId: ""
    readonly property string view: section === "aiAgents" ? "agents" : section === "aiModels" ? model ? "model" : "models" : section === "aiAccounts" ? "accounts" : "overview"
    readonly property var report: query.report?.view === view ? query.report : null
    // Period of the figures on screen; the chosen one until something has arrived.
    readonly property var shownPeriod: query.answered ?? selection
    readonly property var listing: accounts.report
    readonly property var openAccount: section === "aiAccounts" ? listing?.accounts.find(item => item.id === accountId) ?? null : null
    readonly property bool importing: controller?.aiImporting ?? false
    readonly property bool empty: query.report?.has_history === false
    title: view === "model" ? model.model : openAccount?.name ?? ""
    backLabel: view === "model" ? tr("Back to Models") : openAccount ? tr("Back to Accounts") : ""
    usesPeriod: section !== "aiAccounts"
    function tr(text) { return I18n.trFor(pluginId, text); }
    function goBack() { model = null; accountId = ""; scroll.contentY = 0; }
    function handleEscape() {
        if (backLabel === "" && provider === "") return false;
        if (backLabel !== "") goBack(); else provider = "";
        return true;
    }
    function resetForOpening() { goBack(); provider = ""; account = ""; sheet.close(); }
    function narrow(nextProvider, nextAccount) { provider = nextProvider; account = nextAccount; }
    onSectionChanged: goBack()
    onLiveChanged: if (live) controller?.refreshAi()
    // A deleted account must not keep narrowing the reports.
    onListingChanged: if (account !== "" && account !== "unassigned" && !listing.accounts.some(item => item.id === account)) account = "";

    mark: view === "model" ? modelMark : openAccount ? accountMark : null
    actions: section === "aiAccounts" ? openAccount ? editAction : (listing?.accounts.length ?? 0) > 0 ? addAction : null : null
    views: section === "aiAccounts" && !openAccount && (listing?.accounts.length ?? 0) > 0 ? allTime : null
    filters: section !== "aiAccounts" && (view !== "model" || accountFilterUseful) && !empty ? narrowing : null
    readonly property bool accountFilterUseful: (listing?.accounts.length ?? 0) > 0
    Component { id: modelMark; AgentMark { agent: root.model?.provider ?? ""; size: Theme.iconSize } }
    Component { id: accountMark; DIcon { name: root.openAccount?.owner === "company" ? "business" : root.openAccount?.owner === "personal" ? "person" : "category"; size: Theme.iconSize; color: Theme.surfaceText } }
    // Accounts add up everything recorded; saying so where other pages have their period avoids a wrong reading.
    Component { id: allTime; Caption { height: Theme.buttonHeightXS + 2; leftPadding: Theme.spacingM; verticalAlignment: Text.AlignVCenter; text: root.tr("All time") } }
    Component { id: addAction; DButton { objectName: "aiNewAccount"; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; iconName: "add"; iconSize: Theme.iconSizeSmall + 2; text: root.tr("Add account"); onClicked: sheet.show("account", null) } }
    Component { id: editAction; DButton { objectName: "aiAccountEdit"; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; iconName: "edit"; iconSize: Theme.iconSizeSmall + 2; text: root.tr("Edit"); onClicked: sheet.show("account", {id: root.openAccount.id, name: root.openAccount.name, owner: root.openAccount.owner}) } }
    Component {
        id: narrowing
        Row {
            spacing: Theme.spacingS
            DSpinner { objectName: "aiImporting"; anchors.verticalCenter: parent.verticalCenter; visible: root.importing; size: Theme.iconSizeSmall; Accessible.name: root.tr("Reading agent logs") }
            FilterMenu {
                menuName: "aiAgentFilter"
                visible: root.view !== "model"
                label: root.tr("Agent")
                iconName: "smart_toy"
                options: [{value: "", label: root.tr("All agents")}].concat(["codex", "claude"].map(id => ({value: id, label: Ai.agentName(id), image: "image:" + Qt.resolvedUrl(Ai.agentLogo(id))})))
                value: root.provider
                onChosen: value => root.narrow(value, root.account)
            }
            FilterMenu {
                menuName: "aiAccountFilter"
                visible: root.accountFilterUseful
                label: root.tr("Account")
                options: [{value: "", label: root.tr("All accounts")}].concat((root.listing?.accounts ?? []).map(item => ({value: item.id, label: item.name}))).concat([{value: "unassigned", label: root.tr("Not assigned")}])
                value: root.account
                onChosen: value => root.narrow(root.provider, value)
            }
        }
    }

    ReportQuery {
        id: query
        controller: root.controller
        live: root.live && root.section !== "aiAccounts"
        key: "aiReport"
        request: Object.assign({}, root.selection, {operation: "ai_query", view: root.view === "accounts" ? "overview" : root.view, provider: root.model?.provider ?? root.provider, account: root.account, model: root.model?.model ?? "", hour: clock.hour})
    }
    ReportQuery { id: accounts; controller: root.controller; live: root.live; key: "aiAccounts"; request: ({operation: "ai_accounts"}) }
    // The hour limits what an unfinished day is compared with; a page left open follows it.
    Timer { id: clock; property int hour: new Date().getHours(); interval: 60000; repeat: true; running: root.live; triggeredOnStart: true; onTriggered: hour = new Date().getHours() }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onAiChanged() { query.refresh(); accounts.refresh(); }
        function onArchiveChanged() { query.refresh(); accounts.refresh(); }
    }
    AiAccountSheet {
        id: sheet
        controller: root.controller
        listing: root.listing
        today: root.today
        firstDay: root.firstDay
        onSaved: (operation, next) => { accounts.accept(next); if (operation === "ai_account_delete") root.goBack(); }
    }

    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight + Theme.spacingL
        Column {
            id: body
            x: Theme.spacingM
            width: scroll.width - Theme.spacingM * 2
            spacing: Theme.spacingXL
            Notice {
                objectName: "aiPageMessage"
                width: parent.width
                text: query.error || accounts.error || (root.controller?.aiImportError ? root.tr("The agent logs could not be read: %1").arg(root.controller.aiImportError) : "")
                fault: true
                actionText: root.tr("Try again")
                onActivated: { query.ask(); accounts.ask(); root.controller?.refreshAi(); }
            }
            EmptyState {
                objectName: "aiEmptyState"
                width: parent.width
                visible: root.section !== "aiAccounts" && root.empty
                iconName: "smart_toy"
                text: root.importing ? root.tr("Reading the logs of Codex and Claude Code…") : root.tr("No use of Codex or Claude Code was found on this device yet.")
                actionText: root.importing ? "" : root.tr("Look again")
                onActivated: root.controller?.refreshAi()
            }
            Loader {
                width: parent.width
                active: root.view === "overview" && !root.empty
                visible: active
                sourceComponent: AiOverview {
                    report: root.report; selection: root.shownPeriod; today: root.today; firstDay: root.firstDay; scrollHost: scroll
                    onAgentRequested: provider => root.narrow(provider, root.account)
                    onPeriodRequested: next => root.selectionRequested(next)
                }
            }
            Loader {
                width: parent.width
                active: root.view === "agents" && !root.empty
                visible: active
                sourceComponent: AiAgents {
                    report: root.report; selection: root.shownPeriod; today: root.today; firstDay: root.firstDay; scrollHost: scroll; provider: root.provider; importing: root.importing
                    onProviderRequested: provider => root.narrow(provider, root.account)
                    onScanRequested: root.controller?.refreshAi()
                    onPeriodRequested: next => root.selectionRequested(next)
                }
            }
            Loader {
                width: parent.width
                active: root.section === "aiModels" && !root.empty
                visible: active
                sourceComponent: AiModels {
                    report: root.report; detail: root.view === "model"; selection: root.shownPeriod; today: root.today; firstDay: root.firstDay; scrollHost: scroll
                    onModelRequested: entry => { root.model = {provider: entry.provider, model: entry.model}; scroll.contentY = 0; }
                    onPeriodRequested: next => root.selectionRequested(next)
                }
            }
            Loader {
                width: parent.width
                active: root.section === "aiAccounts"
                visible: active
                sourceComponent: AiAccounts {
                    listing: root.listing; openId: root.accountId; today: root.today
                    onEditRequested: (kind, draft) => sheet.show(kind, draft)
                    onAccountRequested: id => { root.accountId = id; scroll.contentY = 0; }
                }
            }
        }
    }
}
