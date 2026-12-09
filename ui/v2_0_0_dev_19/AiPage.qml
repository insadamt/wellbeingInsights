// AI Activity workspace: shared period and filters, token-guarded reports, account listing and edits.
// Depends on the daemon's ai_query and ai_* operations and on the background AI importer.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "AiFormat.js" as Ai

Item {
    id: root
    objectName: "digitalActivityAiPage"
    property var controller: null
    property bool live: false
    property bool externalBack: false
    property string destination: "overview"
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property string provider: ""
    property string account: ""
    property var modelDetail: null
    property var report: null
    property var listing: null
    property bool loading: false
    property string reportToken: ""
    property string listingToken: ""
    property bool listingStale: true
    property string actionToken: ""
    property string queryError: ""
    property string actionError: ""
    property int serial: 0
    property bool loaded: false
    property string lastDate: ""
    readonly property string today: controller?.currentDate || Dates.dateKey(new Date())
    readonly property int firstDay: controller?.firstDayOfWeek ?? 1
    readonly property bool detailOpen: destination === "models" && modelDetail !== null
    readonly property bool accountOpen: destination === "accounts" && (accountsPage.item?.openAccount ?? null) !== null
    readonly property string backDestination: detailOpen ? tr("Back to Models") : accountOpen ? tr("Back to Accounts") : ""
    readonly property var accounts: listing?.accounts ?? []
    readonly property var accountChoices: [{id: "", name: tr("All accounts")}].concat(accounts)
        .concat([{id: "unassigned", name: tr("Unassigned")}])
    readonly property var titles: ({overview: "Overview", agents: "Agents", models: "Models", accounts: "Manage accounts"})
    signal destinationRequested(string section)

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    Component.onCompleted: { lastDate = today; loaded = true; refresh(); controller?.refreshAi(); }
    onControllerChanged: refresh()
    onLiveChanged: if (live) { listingStale = true; refresh(); controller?.refreshAi(); }
    onTodayChanged: {
        if (loaded && selection.anchor === lastDate) selection = {kind: selection.kind, anchor: today};
        lastDate = today;
        refresh();
    }
    onFirstDayChanged: refresh()
    onDestinationChanged: {
        modelDetail = null;
        report = null;
        queryError = "";
        actionError = "";
        scroll.contentY = 0;
        refresh();
    }

    function refresh() {
        if (!loaded || !live || !controller) return;
        if (destination === "accounts") { if (listingStale || !listing) refreshListing(); return; }
        reportToken = "ai:" + Date.now() + ":" + (++serial);
        loading = true;
        controller.requestOperation(Object.assign({}, selection, {
            operation: "ai_query", view: detailOpen ? "model" : destination,
            provider: detailOpen ? modelDetail.provider : provider,
            account: account, model: detailOpen ? modelDetail.model : "",
            hour: new Date().getHours(), request_token: reportToken
        }), "aiReport");
        // The listing only changes with an import or an edit, and the report must not queue behind it.
        if (listingStale || !listing) refreshListing();
    }
    function refreshListing() {
        listingStale = false;
        listingToken = "aiAccounts:" + Date.now() + ":" + (++serial);
        controller.requestOperation({operation: "ai_accounts", request_token: listingToken}, "aiAccounts");
    }
    function select(next) {
        if (!Dates.validSelection(next, today)) return;
        selection = next;
        refresh();
    }
    function filter(nextProvider, nextAccount) {
        if (provider === nextProvider && account === nextAccount) return;
        provider = nextProvider;
        account = nextAccount;
        refresh();
    }
    function openModel(entry) {
        modelDetail = {provider: entry.provider, model: entry.model};
        report = null;
        scroll.contentY = 0;
        refresh();
    }
    function closeModel() {
        modelDetail = null;
        report = null;
        refresh();
    }
    function act(operation, draft) {
        if (!controller || actionToken !== "") return;
        actionError = "";
        actionToken = controller.runAction(operation, "", operation === "ai_account_delete", draft);
    }
    function handleEscape() {
        if (period.editorOpen) { period.cancelEditor(); return true; }
        if (destination === "accounts") return accountsPage.item?.handleEscape() ?? false;
        if (detailOpen) { closeModel(); return true; }
        return false;
    }

    Connections {
        target: root.controller
        function onResultsChanged() {
            const next = root.controller?.results?.aiReport;
            if (root.reportToken && next?.request_token === root.reportToken && root.report !== next) {
                root.queryError = "";
                root.loading = false;
                root.report = next;
            }
            const accounts = root.controller?.results?.aiAccounts;
            if (root.listingToken && accounts?.request_token === root.listingToken) {
                // Accept each listing once, so an edit's newer listing is never replaced by it later.
                root.listingToken = "";
                root.acceptListing(accounts);
            }
        }
        function onAiChanged() { root.listingStale = true; if (root.live) root.refresh(); }
        function onArchiveChanged() { root.listingStale = true; if (root.live) root.refresh(); }
        function onActionCompleted(operation, result, token) {
            if (token !== root.actionToken) return;
            root.actionToken = "";
            root.acceptListing(result);
            accountsPage.item?.completed(operation);
        }
        function onActionFailed(operation, message, token) {
            if (token !== "" && (token === root.reportToken || token === root.listingToken)) { root.loading = false; root.queryError = message; }
            if (token === root.actionToken) { root.actionToken = ""; root.actionError = message; }
        }
    }
    function acceptListing(next) {
        listing = next;
        // An account removed elsewhere must not leave the reports filtered by a missing account.
        if (account !== "" && account !== "unassigned" && !next.accounts.some(item => item.id === account)) {
            account = "";
            refresh();
        }
    }

    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight

        Column {
            id: body
            width: scroll.width
            spacing: Theme.spacingM

            RowLayout {
                width: parent.width
                spacing: Theme.spacingS
                ActivityBackButton {
                    visible: !root.externalBack && (root.detailOpen || root.accountOpen)
                    destinationLabel: root.backDestination
                    onClicked: root.detailOpen ? root.closeModel() : accountsPage.item.close()
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.detailOpen ? root.modelDetail.model : root.accountOpen ? accountsPage.item.openAccount.name
                        : root.tr(root.titles[root.destination] ?? "AI")
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeXLarge
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                DSpinner {
                    objectName: "aiImporting"
                    visible: root.controller?.aiImporting ?? false
                    size: Theme.iconSizeSmall
                    Accessible.name: root.tr("Reading agent logs")
                }
                DActionButton {
                    objectName: "aiAccountEdit"
                    visible: root.accountOpen && (accountsPage.item?.form ?? "") === ""
                    iconName: "edit"
                    tooltipText: root.tr("Edit account")
                    Accessible.name: tooltipText
                    enabled: root.actionToken === ""
                    onClicked: accountsPage.item.editOpen()
                }
                DActionButton {
                    objectName: "aiAccountDelete"
                    visible: root.accountOpen && (accountsPage.item?.form ?? "") === ""
                    iconName: "delete_outline"
                    tooltipText: root.tr("Delete account")
                    Accessible.name: tooltipText
                    enabled: root.actionToken === ""
                    onClicked: accountsPage.item.removeOpen()
                }
                DButton {
                    objectName: "aiNewAccount"
                    visible: root.destination === "accounts" && !root.accountOpen && (accountsPage.item?.form ?? "") === ""
                    text: root.tr("Add account")
                    iconName: "add"
                    variant: "filled"
                    buttonHeight: Theme.buttonHeightXS
                    enabled: root.actionToken === ""
                    onClicked: accountsPage.item?.begin("account", null)
                }
            }
            PeriodNavigation {
                id: period
                visible: root.destination !== "accounts"
                width: parent.width
                compactSelector: true
                today: root.today
                firstDay: root.firstDay
                selection: root.selection
                report: root.report ? {current: {start: root.report.period?.start, end: root.report.period?.end}} : null
                live: root.live && visible
                maximumCalendarHeight: Math.max(240, Math.min(460, root.height - 150))
                onSelectionRequested: next => root.select(next)
                filters: [
                    DDropdown {
                        id: agentFilter
                        objectName: "aiAgentFilter"
                        visible: root.destination === "overview" || root.destination === "models" && !root.detailOpen
                        Accessible.name: root.tr("Agent")
                        text: ""
                        emptyText: root.tr("All agents")
                        dropdownWidth: Math.min(170, root.width * 0.48)
                        width: dropdownWidth
                        optionValues: ["", "codex", "claude"]
                        options: [root.tr("All agents"), Ai.agentName("codex"), Ai.agentName("claude")]
                        optionIcons: ["smart_toy", Ai.agentIcon("codex"), Ai.agentIcon("claude")]
                        currentValue: root.provider
                        onValueChanged: value => root.filter(value, root.account)
                    },
                    DDropdown {
                        id: accountFilter
                        objectName: "aiAccountFilter"
                        visible: root.accounts.length > 0
                        Accessible.name: root.tr("Account")
                        text: ""
                        emptyText: root.tr("All accounts")
                        dropdownWidth: Math.min(190, root.width * 0.48)
                        width: dropdownWidth
                        optionValues: root.accountChoices.map(item => item.id)
                        options: root.accountChoices.map(item => item.name)
                        currentValue: root.account
                        onValueChanged: value => root.filter(root.provider, value)
                    }
                ]
            }
            StyledText {
                objectName: "aiPageMessage"
                width: parent.width
                visible: text !== ""
                text: root.queryError || (root.controller?.aiImportError ? root.tr("Agent logs could not be read") + ": " + root.controller.aiImportError : "")
                color: root.queryError ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.62)
                wrapMode: Text.WordWrap
            }
            DCard {
                objectName: "aiEmptyState"
                width: parent.width
                visible: root.destination !== "accounts" && root.report?.has_history === false
                implicitHeight: emptyBody.implicitHeight + pad * 2
                Column {
                    id: emptyBody
                    width: parent.width
                    spacing: Theme.spacingS
                    DIcon { name: "smart_toy"; size: Theme.iconSizeLarge; color: Theme.withAlpha(Theme.surfaceText, 0.62) }
                    StyledText { width: parent.width; text: root.tr("No AI activity yet"); font.weight: Theme.fontWeightMedium; wrapMode: Text.Wrap }
                    StyledText {
                        width: parent.width
                        text: root.tr("Codex and Claude Code use on this device appears here after their local logs are read.")
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        wrapMode: Text.Wrap
                    }
                }
            }
            Row {
                visible: root.loading && root.report === null
                spacing: Theme.spacingS
                DSpinner { size: Theme.iconSizeSmall }
                StyledText { text: root.tr("Loading"); color: Theme.withAlpha(Theme.surfaceText, 0.62) }
            }
            Loader {
                width: parent.width
                active: root.destination === "overview" && root.report?.view === "overview" && root.report.has_history
                visible: active
                sourceComponent: AiOverview {
                    report: root.report
                    period: root.selection.kind
                    live: root.live
                    scrollHost: scroll
                    onAgentRequested: root.destinationRequested("aiAgents")
                }
            }
            Loader {
                width: parent.width
                active: root.destination === "agents" && root.report?.view === "agents" && root.report.has_history
                visible: active
                sourceComponent: AiAgents {
                    report: root.report
                    period: root.selection.kind
                    live: root.live
                    scrollHost: scroll
                    provider: root.provider
                    importing: root.controller?.aiImporting ?? false
                    onProviderRequested: value => root.filter(value, root.account)
                    onScanRequested: root.controller?.refreshAi()
                }
            }
            Loader {
                width: parent.width
                active: root.destination === "models" && ["models", "model"].includes(root.report?.view) && root.report.has_history
                visible: active
                sourceComponent: AiModels {
                    report: root.report
                    period: root.selection.kind
                    live: root.live
                    scrollHost: scroll
                    onModelRequested: entry => root.openModel(entry)
                }
            }
            Loader {
                id: accountsPage
                width: parent.width
                active: root.destination === "accounts"
                visible: active
                sourceComponent: AiAccounts {
                    listing: root.listing
                    busy: root.actionToken !== ""
                    actionError: root.actionError
                    today: root.today
                    onActionRequested: (operation, draft) => root.act(operation, draft)
                    onFormChanged: { root.actionError = ""; scroll.contentY = 0; }
                }
            }
        }
    }
}
