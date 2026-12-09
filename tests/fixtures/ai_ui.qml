// Checks the AI Activity entry point and every AI destination with real DMS widgets and invented agent logs.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin
import "Plugin/ui/v2_0_0_dev_19/AiFormat.js" as Ai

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
    function costText() { return root.named(root.page, "aiTokenBreakdown")?.costText ?? null; }
    function costNote() { return (root.named(root.page, "aiTokenBreakdown")?.notes ?? []).join(" · "); }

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
                    root.expect(root.page.report.current.responses === 0 && root.costText() === Ai.apiCost({low_micros: 0, high_micros: 0, complete: true}),
                                "A day without responses is not a true zero cost: " + root.costText());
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
                    root.expect(root.matching(root.named(root.page, "aiOverview"), item => item.objectName === "digitalActivityDeltaBadge" && item.visible).length === 0,
                                "All time shows a comparison");
                    const cost = totals.cost;
                    root.expect(cost.low_micros === root.expected.cost.low_micros && cost.high_micros === root.expected.cost.high_micros
                                && cost.unpriced === root.expected.cost.unpriced, "Estimated cost differs from the helper");
                    root.expect(!cost.complete && cost.unpriced > 0 && root.costText() === Ai.apiCost(cost) && root.costText().startsWith("≥"),
                                "Partly priced cost is not a lower bound: " + root.costText());
                    const basis = root.named(root.page, "aiTokenBreakdown")?.basis ?? "";
                    root.expect(basis.includes("not a bill") && basis.includes(Ai.dateLabel(cost.snapshot)) && root.named(root.page, "aiTokenTotal")?.cells.includes(Ai.apiCost(cost))
                                && root.costNote().includes("Not priced") && root.costNote().includes("gpt-test"), "Cost basis or coverage missing: " + root.costNote());
                    root.named(root.page, "aiChartMetric").valueChanged("responses");
                    const chart = root.named(root.page, "wellbeingUsageChart");
                    root.expect(chart.buckets.reduce((sum, bucket) => sum + bucket.seconds, 0) === totals.responses, "Chart does not add up to the responses");
                    root.expect(root.named(root.page, "aiMetric_cost")?.value === Ai.apiCost(cost) && root.fits(root.named(root.page, "aiMetric_cost")),
                                "Cost KPI tile missing or wrong: " + root.named(root.page, "aiMetric_cost")?.value);
                    root.named(root.page, "aiChartMetric").valueChanged("cost");
                    root.expect(chart.buckets.reduce((sum, bucket) => sum + bucket.seconds, 0) === cost.low_micros
                                && chart.measurementFormatter(1500000) === Ai.usd(1500000), "Cost chart does not add up to the lower estimate");
                    root.page.filter("codex", "");
                    root.stage++;
                } else if (root.stage === 4 && root.current() && root.page.report.filters.provider === "codex") {
                    root.expect(root.named(root.page, "aiTokenRow_cache_write")?.cells[1] === "Not reported", "Codex cache writes are not shown as unreported");
                    root.expect(root.page.report.current.cost.low_micros === null && root.costText() === "Not available"
                                && root.costNote().includes("no published rate"), "Unpriced models shown as a cost: " + root.costText());
                    root.expect(!root.named(root.page, "aiAgentSplit"), "Agent split shown for one agent");
                    root.page.filter("", "");
                    root.page.select({kind: "week", anchor: "2026-12-02"});
                    root.stage++;
                } else if (root.stage === 5 && root.current() && root.page.report.period.kind === "week") {
                    const badge = root.named(root.named(root.page, "aiMetric_responses"), "digitalActivityDeltaBadge");
                    root.expect(badge && root.page.report.deltas.responses, "Weekly comparison missing");
                    root.expect(Qt.colorEqual(badge.increaseColor, Theme.error) && !Qt.colorEqual(badge.decreaseColor, Theme.error),
                                "AI comparisons do not use the app-wide red increase and green decrease");
                    for (const id of ["responses", "tokens"]) {
                        const tileBadge = root.named(root.named(root.page, "aiMetric_" + id), "digitalActivityDeltaBadge");
                        const delta = root.page.report.deltas[id];
                        root.expect(tileBadge.tooltipText === Ai.change(delta, id === "tokens") && !/[%(]/.test(tileBadge.tooltipText)
                                    && tileBadge.labelText === (delta.seconds === 0 ? "No change" : delta.percent == null ? "No baseline" : tileBadge.labelText),
                                    "Comparison hover is not the absolute change only: " + tileBadge.tooltipText);
                    }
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
                    root.expect(excluded > 0 && root.matching(status, item => item.visible && String(item.tip ?? "").includes("Excluded logs (not local) " + excluded)).length === 1,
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
                    root.expect(rows.every(row => root.matching(row, item => item.objectName === "digitalActivityDeltaBadge" && item.visible).length === 0),
                                "All time model rows show a comparison");
                    rows.find(row => row.modelData.model === "claude-sonnet-4-6").clicked();
                    root.expect(root.page.detailOpen && root.page.backDestination === "Back to Models", "Model detail did not open");
                    root.stage++;
                } else if (root.stage === 9 && root.current() && root.page.report.view === "model") {
                    root.expect(root.named(root.page, "aiModelMetric_tokens") && root.named(root.page, "aiTokenBreakdown"), "Model detail incomplete");
                    const modelCost = root.page.report.current.cost;
                    // Invented token counts are tiny: the range is real in micro-dollars but both ends round to "< $0.01".
                    root.expect(modelCost.complete && modelCost.low_micros > 0 && modelCost.low_micros < modelCost.high_micros
                                && root.costText() === Ai.apiCost(modelCost) && root.costNote().includes("cache-write duration"),
                                "Model cost range missing: " + root.costText());
                    const rates = root.named(root.page, "aiTokenBreakdown");
                    root.expect(rates && rates.rateSummary.includes("input $3") && rates.rateSummary.includes("cache writes $3.75–$6") && rates.rateSummary.includes("output $15"),
                                "Published rates missing: " + rates?.rateSummary);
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
                    const preset = root.named(root.page, "aiBillPreset");
                    root.expect(preset.optionValues.includes("chatgpt-pro-200") && !preset.optionValues.includes("claude-max") && preset.currentValue === "",
                                "Plan presets are not limited to the account's agents or not Custom by default");
                    const form = root.named(root.page, "aiAccountForm");
                    const ultra = root.page.listing.presets.find(item => item.id === "claude-ultra");
                    root.expect(form.presetLabel(ultra).includes("formerly Max 20x"), "Ultra does not show its former name");
                    root.expect(!root.named(root.page, "aiBillVat").checked && !root.named(root.page, "aiBillVatBreakdown"), "VAT is not off by default");
                    root.named(root.page, "aiBillPlan").text = "Pro";
                    preset.valueChanged("chatgpt-pro-200");
                    root.expect(root.named(root.page, "aiBillAmount").text === "200.00" && root.named(root.page, "aiBillCurrency").text === "USD"
                                && root.named(root.page, "aiBillPlan").text === "Pro", "Preset did not fill the price or replaced a typed name");
                    const startField = root.named(root.page, "aiFormStart"), endField = root.named(root.page, "aiFormEnd");
                    root.expect(Ai.validDate(startField.text) && endField.text === Ai.cycleEnd(startField.text, 1), "Preset did not fill its billing cycle");
                    root.named(root.page, "aiFormStartCalendar").clicked();
                    const picker = root.named(root.page, "aiDatePicker");
                    root.expect(picker && picker.target === "start", "Calendar did not open on the first day");
                    picker.picked("2026-01-31");
                    root.expect(startField.text === "2026-01-31" && endField.text === "2026-02-27" && !root.named(root.page, "aiDatePicker"),
                                "Picking a start did not move the cycle end: " + endField.text);
                    root.named(root.page, "aiDateShortcut_thisMonth").clicked();
                    root.expect(startField.text.endsWith("-01") && endField.text === Ai.monthEnd(startField.text), "This month shortcut wrong");
                    root.named(root.page, "aiFormStart").text = "2026-12-01";
                    root.named(root.page, "aiFormEnd").text = "2026-12-31";
                    root.named(root.page, "aiBillAmount").text = "20,50";
                    root.named(root.page, "aiBillCurrency").text = "usd";
                    root.named(root.page, "aiBillPayer").text = "Company";
                    root.named(root.page, "aiBillVat").toggled(true);
                    const breakdown = root.named(root.page, "aiBillVatBreakdown")?.text ?? "";
                    root.expect(breakdown.includes(Ai.money(2050, "USD")) && breakdown.includes(Ai.money(410, "USD")) && breakdown.includes(Ai.money(2460, "USD")),
                                "VAT breakdown wrong: " + breakdown);
                    root.named(root.page, "aiFormSave").clicked();
                    root.stage++;
                } else if (root.stage === 14 && accounts[0]?.bills.length === 1 && root.page.actionToken === "") {
                    const bill = accounts[0].bills[0];
                    root.expect(accounts[0].spent[0].amount_cents === 2460 && accounts[0].spent[0].currency === "USD" && bill.tax_cents === 410
                                && bill.tax_mode === "added" && bill.preset === "chatgpt-pro-200" && bill.plan === "Pro", "Bill with VAT not saved exactly");
                    root.named(root.page, "aiAccounts").begin("bill", Object.assign({account_id: accounts[0].id}, bill));
                    root.expect(root.named(root.page, "aiBillAmount").text === "20.50" && root.named(root.page, "aiBillVat").checked
                                && root.named(root.page, "aiBillPreset").currentValue === "chatgpt-pro-200", "Saved bill did not reopen as entered");
                    root.named(root.page, "aiFormSave").clicked();
                    root.stage++;
                } else if (root.stage === 15 && root.page.actionToken === "" && root.page.listing.accounts[0]?.bills.length === 1) {
                    const bill = accounts[0].bills[0];
                    root.expect(bill.amount_cents === 2460 && bill.tax_cents === 410, "Saving unchanged taxed twice or changed the bill");
                    root.named(root.page, "aiAccounts").begin("bill", Object.assign({account_id: accounts[0].id}, bill));
                    root.named(root.page, "aiBillVat").toggled(false);
                    root.named(root.page, "aiFormSave").clicked();
                    root.stage++;
                } else if (root.stage === 16 && root.page.actionToken === "" && accounts[0]?.bills[0]?.tax_cents === null) {
                    root.expect(accounts[0].bills[0].amount_cents === 2050 && accounts[0].spent[0].amount_cents === 2050, "VAT off did not keep the entered price");
                    const listed = root.named(root.page, "aiAccountRow");
                    root.expect(listed && listed.cells[0] === "Fixture Work" && listed.cells[5] === Ai.money(2050, "USD"), "Account list row missing: " + listed?.cells);
                    listed.clicked();
                    root.expect(root.page.backDestination === "Back to Accounts" && root.named(root.page, "aiAccountUsage"), "Account page did not open");
                    root.expect(root.view.handleKeyEvent({key: Qt.Key_Escape}) && root.page.backDestination === "" && root.named(root.page, "aiAccountList"),
                                "Escape did not return to the account list");
                    root.named(root.page, "aiAccountRow").clicked();
                    const row = root.named(root.page, "aiBillRow");
                    root.expect(row && row.details.startsWith(Ai.rangeLabel("2026-12-01", "2026-12-31", "")) && !row.details.includes("VAT"),
                                "Bill without VAT shows tax: " + row?.details);
                    root.named(root.page, "aiAccountDelete").clicked();
                    root.named(root.page, "aiDeleteConfirm").clicked();
                    root.stage++;
                } else if (root.stage === 17 && root.page.listing.accounts.length === 0 && root.page.actionToken === "") {
                    root.expect(root.page.listing.unassigned.length === 2, "Deleting the account lost its activity");
                    root.expect(root.page.backDestination === "" && !root.named(root.page, "aiAccountUsage"), "Deleting the open account did not return to the list");
                    daemon.independentWindow.contentItem.Window.window.width = 560;
                    root.view.navigate("aiOverview");
                    root.stage++;
                } else if (root.stage === 18 && root.current() && root.page.report.view === "overview" && root.page.report.period.kind === "all") {
                    root.expect(root.page.report.current.responses === root.expected.responses, "Usage changed after account deletion");
                    root.expect(root.fits(root.named(root.page, "aiMetric_tokens")) && root.fits(root.named(root.page, "aiMetric_cost")) && root.fits(root.named(root.page, "aiTokenBreakdown")), "Narrow layout overflows");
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
