// The AI pages from an empty device to a deleted account: importing invented logs, usage, agents, models with rates,
// accounts, assigned days and bills. Expected totals come from the helper on a separate copy of the same logs.
// Depends on UiSteps.qml and check_ai_ui.py.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin
import "Plugin/ui/v2_0_0_dev_40/AiFormat.js" as Ai
import "Plugin/ui/v2_0_0_dev_40/AiMeasures.js" as Measures

ShellRoot {
    id: root
    readonly property var expected: JSON.parse(Quickshell.env("AI_UI_EXPECT"))
    readonly property var view: ui.matching(daemon.independentWindow?.contentItem ?? null, item => typeof item.queryKey === "string")[0] ?? null
    readonly property var page: view?.page ?? null
    readonly property var report: page?.report ?? null
    readonly property var accounts: page?.listing?.accounts ?? []
    function settled() { return !daemon.busy && daemon.pending.length === 0; }
    function form() { return ui.sheets(root.view).find(item => item.objectName === "aiAccountForm" && item.visible) ?? null; }
    function sum(values) { return values.reduce((total, value) => total + (value ?? 0), 0); }
    function segment(name, value) { return ui.matching(ui.named(name), item => item.modelData?.value === value)[0]; }

    Process {
        id: copy
        command: ["cp", "-a", Quickshell.env("AI_UI_FIXTURE_HOME") + "/.", Quickshell.env("HOME")]
        onExited: daemon.refreshAi()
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
    Component.onCompleted: { Style.theme = Theme; Style.settings = SettingsData; daemon.openWindow("", "aiOverview"); }

    UiSteps {
        id: ui
        check: "AI_UI"
        scope: root.view?.Window.window?.contentItem ?? null
        onFinished: passed => Qt.exit(passed ? 0 : 1)
        steps: [
            // ===== Usage =====
            ["an empty device says so and offers to look again", () => {
                if (!ui.named("aiEmptyState") || daemon.aiImporting) return false;
                ui.expect(!ui.named("aiOverview") && ui.shows("Look again"), "The empty state is incomplete");
                ui.anywhere(daemon, item => item.importerPath !== undefined).minimumGapMs = 0;
                copy.running = true;
            }],
            ["new logs appear by themselves; a day without use costs exactly nothing", () => {
                if (!root.report?.has_history || !root.settled()) return false;
                ui.equal([root.report.period.kind, ui.named("aiMetric_tokens").value, ui.named("aiMetric_cost").value], ["day", "0", Ai.usd(0)], "Today");
                root.view.select({kind: "all", anchor: daemon.currentDate});
            }],
            ["all time adds up to what the logs contain", () => {
                if (root.report?.period.kind !== "all") return false;
                const totals = root.report.current;
                for (const key of ["sessions", "prompts", "responses", "responses_derived"]) ui.equal(totals[key], root.expected[key], key);
                ui.equal(totals.tokens.total, root.expected.tokens, "Tokens");
                ui.equal([totals.cost.low_micros, totals.cost.high_micros, totals.cost.unpriced], [root.expected.cost.low_micros, root.expected.cost.high_micros, root.expected.cost.unpriced], "Cost");
                ui.equal(ui.named("aiMetric_responses").value, Ai.count(totals.responses), "Shown responses");
                ui.equal(ui.named("aiMetric_cost").value, Measures.cost(totals.cost), "Shown cost");
                ui.expect(!/[<>≤≥]/.test(ui.named("aiMetric_cost").value), "A partly priced cost carries a sign");
                ui.equal(ui.all("digitalActivityChange", ui.named("aiOverview")).length, 0, "Comparisons over all time");
                ui.equal(ui.all("aiAgentRow").length, 2, "Agents");
            }],
            ["the chart follows its measure and adds up", () => {
                const chart = ui.named("wellbeingUsageChart");
                ui.equal(root.sum(chart.values), root.expected.tokens, "Tokens in the chart");
                ui.choose("aiChartMetric", "responses");
                ui.equal(root.sum(chart.values), root.expected.responses, "Responses in the chart");
                ui.choose("aiChartMetric", "cost");
                ui.equal(root.sum(chart.values), root.expected.cost.low_micros, "Cost in the chart");
                const notes = ui.named("digitalActivityTableNotes").note;
                ui.expect(notes.includes("Not a bill") && notes.includes("Not priced") && notes.includes("gpt-test"), "What the estimate leaves out is not explained: " + notes);
            }],
            ["one agent alone keeps unreported tokens apart from zero", () => {
                if (root.page.provider === "") { ui.choose("aiAgentFilter", "codex"); return false; }
                if (root.report?.filters.provider !== "codex") return false;
                ui.expect(ui.shows("Not reported", ui.named("aiTokenRow_cache_write")), "Cache writes of Codex read as a number");
                ui.equal(ui.named("aiMetric_cost").value, "—", "Cost of unpriced models");
                ui.expect(!ui.named("aiAgentSplit"), "One agent is still split by agent");
                ui.press(Qt.Key_Escape);
                ui.equal(root.page.provider, "", "Filter after Escape");
                root.view.select({kind: "week", anchor: "2026-12-02"});
            }],
            ["a week is compared with the one before", () => {
                if (root.report?.period.kind !== "week" || root.report.filters.provider !== "") return false;
                // One agent's logs begin in the middle of the week before; what there is of it is still compared.
                ui.equal(root.report.comparison_basis.mode, "full", "Comparison with a partly recorded week");
                ui.expect(ui.shows("the previous week"), "The page does not name the week before");
                ui.expect(ui.named("digitalActivityChange", ui.named("aiMetric_responses"))?.visible, "No change against a partly recorded week");
                root.view.select({kind: "all", anchor: daemon.currentDate});
            }],
            // ===== Agents and models =====
            ["agents state their limits and how much of their logs was read", () => {
                if (root.view.currentSection !== "aiAgents") { ui.click("digitalActivityPage_aiAgents"); return false; }
                if (root.report?.view !== "agents" || root.report.period.kind !== "all") return false;
                ui.equal([ui.all("aiAgentCard").length, ui.all("aiImportSource").length], [2, 2], "Rows");
                ui.expect(ui.named("aiClaudeLimits")?.note.includes("background"), "The limits of Claude Code's logs are not stated");
                ui.expect(ui.all("aiImportSource").some(row => row.row.note.includes("not from this device")), "Logs left out are not reported");
                ui.click(ui.all("aiAgentCard").find(row => row.row.id === "claude"));
            }],
            ["a click on an agent narrows its history", () => {
                if (root.report?.filters.provider !== "claude") return false;
                ui.expect(root.sum(ui.named("wellbeingUsageChart").values) > 0 && ui.shows("In chart"), "The chart did not follow the agent");
                ui.press(Qt.Key_Escape);
            }],
            ["models list their cost, and one opens with its published rates", () => {
                if (root.view.currentSection !== "aiModels") { ui.click("digitalActivityPage_aiModels"); return false; }
                if (!root.page.model) {
                    if (root.report?.view !== "models" || root.report.filters.provider !== "") return false;
                    ui.equal(ui.all("aiModelRow").length, root.expected.models, "Models");
                    ui.click(ui.all("aiModelRow").find(row => row.row.model === "claude-sonnet-4-6"));
                    return false;
                }
                if (root.report?.view !== "model") return false;
                ui.equal(root.view.backDestination, "Back to Models", "Back target");
                const shown = ui.texts(ui.named("aiTokenBreakdown"));
                for (const rate of ["$3", "$3.75–$6", "$15"]) ui.expect(shown.includes(rate), "Rate " + rate + " is missing: " + shown);
                ui.press(Qt.Key_Escape);
                ui.equal(root.page.model, null, "Model after Escape");
            }],
            // ===== Accounts =====
            ["without accounts the page explains itself and keeps days unassigned", () => {
                if (root.view.currentSection !== "aiAccounts") { ui.click("digitalActivityPage_aiAccounts"); return false; }
                if (!ui.named("aiNoAccounts")) return false;
                ui.equal(ui.all("aiUnassignedRow").length, 2, "Unassigned stretches");
                ui.click("aiEmptyAddAccount");
            }],
            ["an account needs a name", () => {
                if (root.accounts.length === 1) return !root.form();
                if (!root.form()?.opened) return false;
                ui.once("account", () => {
                    ui.expect(!ui.named("aiFormSave").enabled && ui.shows("Enter a name"), "The sheet does not say what is missing");
                    ui.type(ui.named("aiAccountName"), "Fixture Work");
                    ui.click(root.segment("aiAccountOwner", "company"));
                    ui.click("aiFormSave");
                });
                return false;
            }],
            ["an unassigned stretch is assigned with its own days", () => {
                if (root.accounts[0].periods.length === 1) { ui.expect(root.page.listing.unassigned.every(gap => gap.provider !== "codex"), "Codex is still unassigned"); return !root.form(); }
                const gap = root.page.listing.unassigned.find(item => item.provider === "codex");
                if (!root.form()) { ui.once("open gap", () => ui.click(ui.all("aiUnassignedRow").find(row => row.row.gap.provider === "codex"))); return false; }
                if (!root.form().opened) return false;
                ui.once("assign", () => { ui.equal([ui.named("aiFormStart").text, ui.named("aiFormEnd").text, root.form().agent], [gap.start, gap.end, "codex"], "Suggested days"); ui.click("aiFormSave"); });
                return false;
            }],
            ["days another account covers are refused, in words, inside the sheet", () => {
                if (root.page.accountId === "") { ui.click("aiAccountRow"); return false; }
                if (!root.form()) { ui.once("open overlap", () => ui.click("aiAddPeriod")); return false; }
                if (!root.form().opened) return false;
                ui.once("overlap", () => { ui.named("aiFormStart").text = "2026-12-01"; ui.click("aiFormSave"); });
                if (root.form().error === "") return false;
                ui.expect(root.form().error.includes("already active") && ui.shows("already active"), "The refusal is not shown: " + root.form().error);
                root.form().close();
            }],
            ["a bill takes its price, cycle and VAT from a plan", () => {
                if (root.accounts[0].bills.length === 1) {
                    const bill = root.accounts[0].bills[0];
                    ui.equal([bill.plan, bill.start, bill.end, bill.amount_cents, bill.tax_cents, bill.preset, bill.payer], ["ChatGPT Pro 200", "2026-01-31", "2026-02-27", 24000, 4000, "chatgpt-pro-200", "Company"], "Saved bill");
                    return !root.form();
                }
                const form = root.form();
                if (!form) { ui.once("open bill", () => ui.click("aiAddBill")); return false; }
                if (!form.opened) return false;
                ui.once("bill", () => {
                    ui.expect(!ui.named("aiFormSave").enabled && ui.shows("Choose a plan"), "The sheet does not say what is missing");
                    ui.expect(form.presets.every(plan => plan.provider === "codex"), "Plans of an agent this account does not use");
                    ui.choose("aiBillPreset", "chatgpt-pro-200");
                    ui.equal([ui.named("aiBillAmount").text, ui.named("aiBillCurrency").text], ["200.00", "USD"], "List price");
                    ui.click("aiFormStartCalendar");
                    ui.named("aiDatePicker").chosen({kind: "day", anchor: "2026-01-31"});
                    ui.expect(!ui.named("aiDatePicker") && ui.shows("28 days"), "The cycle does not end the day before it renews: " + ui.named("aiDateSummary").text);
                    ui.named("aiBillVat").toggled(true);
                    ui.expect(["$40.00", "$240.00"].every(sum => ui.shows(sum, ui.named("aiBillVatBreakdown"))), "VAT is not broken down");
                    ui.type(ui.named("aiBillPayer"), "Company");
                    ui.click("aiFormSave");
                });
                return false;
            }],
            ["saving a bill unchanged never taxes it twice", () => {
                const form = root.form(), bill = root.accounts[0].bills[0];
                if (ui.done.includes("resave") && !form) { ui.equal([bill.amount_cents, bill.tax_cents], [24000, 4000], "Bill after saving again"); return true; }
                if (!form) { ui.once("reopen bill", () => ui.click("aiBillRow")); return false; }
                if (!form.opened) return false;
                ui.once("resave", () => { ui.equal([ui.named("aiBillAmount").text, ui.named("aiBillVat").checked], ["200.00", true], "Reopened bill"); ui.click("aiFormSave"); });
                return false;
            }],
            ["the next bill continues where the last one ended", () => {
                const form = root.form();
                if (!form) { ui.once("renew", () => ui.click("aiAddBill")); return false; }
                if (!form.opened) return false;
                ui.equal([ui.named("aiFormStart").text, ui.named("aiBillAmount").text, ui.named("aiBillPayer").text, ui.named("aiFormSave").enabled], ["2026-02-28", "200.00", "Company", true], "Renewal");
                ui.press(Qt.Key_Escape);
            }],
            ["deleting the account keeps its use and returns to the list", () => {
                const form = root.form();
                if (root.accounts.length === 0) {
                    ui.equal([root.page.listing.unassigned.length, root.view.backDestination], [2, ""], "After deleting");
                    return !form;
                }
                if (!form) { ui.once("edit account", () => ui.click("aiAccountEdit")); return false; }
                if (!form.opened || form.step === "bill") return false;
                ui.once("delete account", () => {
                    ui.click("aiFormDelete");
                    ui.expect(ui.shows("“Fixture Work”"), "The question does not name the account");
                    ui.click("aiDeleteConfirm");
                });
                return false;
            }]
        ]
    }
}
