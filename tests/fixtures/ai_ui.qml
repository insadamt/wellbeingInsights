// Checks the AI Activity entry point and every AI destination with real DMS widgets and invented agent logs.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin

ShellRoot {
    id: root
    property int stage: 0
    property var view: null
    property var page: null
    property var expected: JSON.parse(Quickshell.env("AI_UI_EXPECT"))
    property var collector: null
    Process {
        id: copy
        command: ["cp", "-a", Quickshell.env("AI_UI_FIXTURE_HOME") + "/.", Quickshell.env("HOME")]
        onExited: code => {
            if (code !== 0) { console.error("AI_UI_FAIL could not copy fixture logs"); Qt.exit(1); }
            daemon.refreshAi();
        }
    }
    QtObject {
        id: service
        property var controller: null
        signal pluginDataChanged(string pluginId)
        function loadPluginData(id, key, fallback) { return key === "keyboardTracking" ? false : fallback; }
        function savePluginData() {}
        function setGlobalVar(id, name, value) { controller = value; }
        function getGlobalVar(id, name, fallback) { return controller ?? fallback; }
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }

    Component.onCompleted: {
        Style.theme = Theme;
        Style.settings = SettingsData;
        daemon.openWindow();
    }
    function matching(item, predicate) {
        if (!item) return [];
        let found = predicate(item) ? [item] : [];
        for (const child of item.children ?? []) found = found.concat(matching(child, predicate));
        return found;
    }
    function named(item, name) { return matching(item, child => child.objectName === name && child.visible)[0] ?? null; }
    function all(item, name) { return matching(item, child => child.objectName === name && child.visible); }
    function expect(value, message) { if (!value) throw new Error(message); }
    function fits(item) {
        const position = item.mapToItem(root.page, 0, 0);
        return item.visible && item.width > 0 && position.x >= -1 && position.x + item.width <= root.page.width + 1;
    }
    function current() { return root.page.report?.request_token === root.page.reportToken && !root.page.loading; }

    Timer {
        running: true
        interval: 35000
        onTriggered: { console.error("AI_UI_FAIL timeout", root.stage, root.page?.reportToken, root.page?.queryError); Qt.exit(1); }
    }
    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            try {
                const accounts = root.page?.listing?.accounts ?? [];
                if (root.stage === 0 && daemon.independentWindow?.visible) {
                    root.view = root.matching(daemon.independentWindow.contentItem, item => typeof item.queryKey === "string")[0];
                    const tab = root.named(root.view, "digitalActivityAiTab");
                    const primary = root.named(root.view, "digitalActivityPrimaryNavigation");
                    const gear = root.named(root.view, "digitalActivitySettingsGear");
                    root.expect(tab?.text === "AI" && primary.x + primary.width <= gear.x, "AI tab missing, unlabelled or overlapping Settings");
                    tab.clicked();
                    root.page = root.named(root.view, "digitalActivityAiPage");
                    root.expect(root.view.currentArea === "ai" && root.view.currentSection === "aiOverview" && root.page, "AI Overview did not open");
                    root.stage++;
                } else if (root.stage === 1 && root.current() && root.page.report.has_history === false) {
                    root.expect(root.named(root.page, "aiEmptyState") && !root.named(root.page, "aiOverview"), "Empty state missing");
                    // Logs appear while the window is open; the next requested import must pick them up.
                    root.collector = root.matching(daemon, item => item.importerPath !== undefined)[0];
                    root.collector.minimumGapMs = 0;
                    copy.running = true;
                    root.stage++;
                } else if (root.stage === 2) {
                    if (!root.page.report?.has_history || !root.current()) return;
                    root.expect(root.page.report.period.kind === "day", "Overview did not start on today");
                    root.page.select({kind: "all", anchor: daemon.currentDate});
                    root.stage++;
                } else if (root.stage === 3 && root.current() && root.page.report.period.kind === "all") {
                    const totals = root.page.report.current;
                    for (const key of ["sessions", "prompts", "responses", "responses_derived"])
                        root.expect(totals[key] === root.expected[key], key + " differs: " + totals[key] + " vs " + root.expected[key]);
                    root.expect(totals.tokens.total === root.expected.tokens, "Token total differs");
                    const tile = root.named(root.page, "aiMetric_responses");
                    root.expect(tile && root.fits(tile) && tile.value === totals.responses.toLocaleString(Qt.locale(), "f", 0), "Responses tile is wrong or overflows");
                    root.expect(root.named(root.page, "aiCalculatedNote")?.visible, "Calculated history is not marked");
                    root.expect(root.named(root.page, "aiCacheWriteNote"), "Mixed cache writes are not explained");
                    root.expect(root.all(root.page, "aiAgentRow").length === 2, "Agent split missing");
                    root.named(root.page, "aiChartMetric").valueChanged("responses");
                    const chart = root.named(root.page, "wellbeingUsageChart");
                    root.expect(chart.buckets.reduce((sum, bucket) => sum + bucket.seconds, 0) === totals.responses, "Chart does not add up to the responses");
                    root.page.filter("codex", "");
                    root.stage++;
                } else if (root.stage === 4 && root.current() && root.page.report.filters.provider === "codex") {
                    root.expect(root.named(root.page, "aiTokenValue_cache_write")?.text === "Not reported", "Codex cache writes are not shown as unreported");
                    root.expect(!root.named(root.page, "aiAgentSplit"), "Agent split shown for one agent");
                    root.page.filter("", "");
                    root.page.select({kind: "week", anchor: "2026-12-02"});
                    root.stage++;
                } else if (root.stage === 5 && root.current() && root.page.report.period.kind === "week") {
                    const badge = root.named(root.named(root.page, "aiMetric_responses"), "digitalActivityDeltaBadge");
                    root.expect(badge && root.page.report.deltas.responses, "Weekly comparison missing");
                    root.expect(Qt.colorEqual(badge.increaseColor, root.page.increaseColor) && Qt.colorEqual(badge.decreaseColor, root.page.decreaseColor)
                                && !Qt.colorEqual(badge.increaseColor, Theme.error), "AI comparisons are not neutral amber and blue");
                    root.page.select({kind: "all", anchor: daemon.currentDate});
                    root.view.navigate("aiAgents");
                    root.stage++;
                } else if (root.stage === 6 && root.current() && root.page.report.view === "agents") {
                    root.expect(root.all(root.page, "aiAgentCard").length === 2, "Agent cards missing");
                    root.expect(root.named(root.page, "aiClaudeLimits"), "Claude log limits are not stated");
                    const status = root.named(root.page, "aiImportStatus");
                    root.expect(status && root.all(status, "aiImportSource").length === 2 && root.page.report.status.last_import, "Import status incomplete");
                    const codex = root.page.report.status.providers.find(item => item.id === "codex");
                    const excluded = Object.keys(codex.diagnostics).filter(key => key.startsWith("excluded:")).reduce((sum, key) => sum + codex.diagnostics[key], 0);
                    root.expect(excluded > 0 && root.matching(status, item => item.visible && String(item.text ?? "").includes("Excluded logs (not local) " + excluded)).length === 1,
                                "Excluded remote logs not reported");
                    root.named(root.page, "aiChartAgent").valueChanged("claude");
                    root.stage++;
                } else if (root.stage === 7 && root.current() && root.page.report.filters.provider === "claude") {
                    root.expect(root.page.report.chart.some(point => point.responses > 0), "Agent chart did not switch to Claude Code");
                    root.page.filter("", "");
                    root.view.navigate("aiModels");
                    root.stage++;
                } else if (root.stage === 8 && root.current() && root.page.report.view === "models") {
                    const rows = root.all(root.page, "aiModelRow");
                    root.expect(rows.length === root.expected.models && rows.every(row => root.fits(row)), "Model ranking incomplete or overflowing");
                    rows[0].clicked();
                    root.expect(root.page.detailOpen && root.page.backDestination === "Back to Models", "Model detail did not open");
                    root.stage++;
                } else if (root.stage === 9 && root.current() && root.page.report.view === "model") {
                    root.expect(root.named(root.page, "aiModelMetric_tokens") && root.named(root.page, "aiTokenBreakdown"), "Model detail incomplete");
                    root.expect(root.view.handleKeyEvent({key: Qt.Key_Escape}) && !root.page.detailOpen, "Escape did not return to Models");
                    root.view.navigate("aiAccounts");
                    root.stage++;
                } else if (root.stage === 10 && root.page.listing && root.page.destination === "accounts") {
                    root.expect(root.named(root.page, "aiNoAccounts") && root.all(root.page, "aiUnassignedRow").length === 2, "Empty account state or unassigned activity missing");
                    root.expect(!root.named(root.page, "aiAssign").enabled, "Assign enabled without accounts");
                    root.named(root.page, "aiNewAccount").clicked();
                    root.named(root.page, "aiAccountName").text = "Fixture Work";
                    root.named(root.page, "aiFormSave").clicked();
                    root.stage++;
                } else if (root.stage === 11 && accounts.length === 1 && root.page.actionToken === "") {
                    root.expect(accounts[0].name === "Fixture Work" && accounts[0].owner === "personal", "Account not saved");
                    const codexGap = root.all(root.page, "aiUnassignedRow").find(row => row.modelData.provider === "codex");
                    root.named(codexGap, "aiAssign").clicked();
                    root.expect(root.named(root.page, "aiFormStart").text === codexGap.modelData.start, "Assign did not pre-fill the gap");
                    root.named(root.page, "aiFormSave").clicked();
                    root.stage++;
                } else if (root.stage === 12 && accounts[0]?.periods.length === 1 && root.page.actionToken === "") {
                    root.expect(root.page.listing.unassigned.every(gap => gap.provider !== "codex"), "Assigned Codex activity is still unassigned");
                    const accountsPage = root.named(root.page, "aiAccounts");
                    accountsPage.begin("period", {account_id: accounts[0].id, provider: "codex", start: "2026-12-01"});
                    root.named(root.page, "aiFormSave").clicked();
                    root.stage++;
                } else if (root.stage === 13 && root.page.actionError !== "") {
                    root.expect(root.named(root.page, "aiFormError")?.text.includes("already active"), "Overlap error not shown in the form");
                    root.named(root.page, "aiFormCancel").clicked();
                    root.named(root.page, "aiAccounts").begin("bill", {account_id: accounts[0].id});
                    root.named(root.page, "aiBillPlan").text = "Pro";
                    root.named(root.page, "aiFormStart").text = "2026-12-01";
                    root.named(root.page, "aiFormEnd").text = "2026-12-31";
                    root.named(root.page, "aiBillAmount").text = "20,50";
                    root.named(root.page, "aiBillCurrency").text = "usd";
                    root.named(root.page, "aiBillPayer").text = "Company";
                    root.named(root.page, "aiFormSave").clicked();
                    root.stage++;
                } else if (root.stage === 14 && accounts[0]?.bills.length === 1 && root.page.actionToken === "") {
                    root.expect(accounts[0].spent[0].amount_cents === 2050 && accounts[0].spent[0].currency === "USD", "Bill amount not saved exactly");
                    root.named(root.page, "aiAccountDelete").clicked();
                    root.named(root.page, "aiDeleteConfirm").clicked();
                    root.stage++;
                } else if (root.stage === 15 && root.page.listing.accounts.length === 0 && root.page.actionToken === "") {
                    root.expect(root.page.listing.unassigned.length === 2, "Deleting the account lost its activity");
                    daemon.independentWindow.contentItem.Window.window.width = 560;
                    root.view.navigate("aiOverview");
                    root.stage++;
                } else if (root.stage === 16 && root.current() && root.page.report.view === "overview" && root.page.report.period.kind === "all") {
                    root.expect(root.page.report.current.responses === root.expected.responses, "Usage changed after account deletion");
                    root.expect(root.fits(root.named(root.page, "aiMetric_tokens")) && root.fits(root.named(root.page, "aiTokenBreakdown")), "Narrow layout overflows");
                    root.view.switchArea("wellbeing");
                    root.expect(root.view.currentSection === "insights", "Existing Wellbeing route was lost");
                    root.view.switchArea("ai");
                    root.expect(root.view.currentSection === "aiOverview", "AI destination was not preserved");
                    console.warn("AI_UI_PASS");
                    Qt.exit(0);
                }
            } catch (error) {
                console.error("AI_UI_FAIL", root.stage, error, error.stack);
                Qt.exit(1);
            }
        }
    }
}
