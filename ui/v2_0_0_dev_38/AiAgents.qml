// The agents side by side on one time axis, their totals, and how much of their logs has been read. Choosing one narrows
// the page to its own history.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "AiMeasures.js" as Measures
import "Presentation.js" as Dates

Column {
    id: root
    objectName: "aiAgents"
    property var report: null
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    property var scrollHost: null
    property string provider: ""
    property bool importing: false
    property string measure: "tokens"
    readonly property var status: report?.status ?? null
    readonly property var agents: report?.agents ?? []
    // The board reads the same shape as the overview: one track per agent, each with its own comparison.
    readonly property var board: report === null ? null : ({period: report.period.kind, labels: (report.chart ?? []).map(point => point.label || point.date), now_hour: selection.kind === "day" && selection.anchor === today ? new Date().getHours() : null,
        tracks: agents.map(agent => {
            const total = Measures.amount(agent, measure), delta = agent.deltas?.[measure] ?? null, basis = report.comparison_basis;
            return {id: agent.id, total: total, delta: delta, previous: delta === null ? null : total - delta.seconds, basis: delta !== null && basis.mode === "uneven" ? Object.assign({}, basis, {mode: basis.whole ? "whole" : "elapsed"}) : basis,
                values: report.tracks?.[agent.id]?.[measure].values ?? [], ghost: report.tracks?.[agent.id]?.[measure].ghost ?? []};
        })})
    signal providerRequested(string provider)
    signal scanRequested()
    signal periodRequested(var selection)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function noteOf(agent) {
        const rebuilt = [agent.prompts_derived ? tr("%1 prompts").arg(Ai.count(agent.prompts_derived)) : "", agent.responses_derived ? tr("%1 responses").arg(Ai.count(agent.responses_derived)) : "", agent.tokens_derived?.total ? tr("%1 tokens").arg(Ai.tokens(agent.tokens_derived.total)) : ""].filter(part => part).join(", ");
        return [agent.id === "claude" ? tr("Claude Code logs leave out background requests, and an interrupted reply keeps only what was written.") : "", rebuilt ? tr("Reconstructed from older logs: %1.").arg(rebuilt) : ""].filter(part => part).join("\n");
    }
    function problemsOf(source) {
        const files = source.files ?? {}, found = source.diagnostics ?? {};
        const excluded = Object.keys(found).filter(key => key.startsWith("excluded:")).reduce((sum, key) => sum + found[key], 0);
        return [[excluded, "%1 logs left out because they are not from this device"], [found.excluded_rows, "%1 entries left out because they are not from this device"], [files.skipped, "%1 logs skipped"],
            [files.unsupported, "%1 logs with a compression that cannot be read"], [found.malformed_lines, "%1 damaged lines"]].filter(([count]) => count > 0).map(([count, text]) => tr(text).arg(Ai.count(count))).join("\n");
    }
    AiHistory { width: parent.width; visible: root.report !== null && root.provider !== ""; menuName: "aiAgentsChartMetric"; offered: ["tokens", "responses", "prompts", "sessions"]; report: root.report; selection: root.selection; today: root.today; firstDay: root.firstDay; scrollHost: root.scrollHost; onOpened: next => root.periodRequested(next) }
    Column {
        width: parent.width
        visible: root.report !== null && root.provider === ""
        spacing: Theme.spacingS
        SectionTitle {
            width: parent.width
            title: root.selection.kind === "day" ? root.tr("By hour") : root.tr("History")
            FilterMenu { menuName: "aiAgentsMeasure"; label: root.tr("Chart"); filters: false; options: Measures.MEASURES.filter(item => item.id !== "cost").map(item => ({value: item.id, label: root.tr(item.label)})); value: root.measure; onChosen: value => root.measure = value }
        }
        TrackBoard {
            objectName: "aiAgentBoard"
            width: parent.width
            height: implicitHeight
            report: root.board
            sharesScale: true
            rowHeight: Theme.fontSizeMedium * 5.6
            sources: root.agents.map(agent => ({id: agent.id, label: Ai.agentName(agent.id), logo: Ai.agentLogo(agent.id), icon: Ai.agentIcon(agent.id), page: agent.id, format: value => Measures.format(value, root.measure)}))
            selection: root.selection
            today: root.today
            firstDay: root.firstDay
            narrow: width < Theme.fontSizeMedium * 44
            barsX: narrow ? Math.max(width * 0.36, Theme.fontSizeMedium * 9.4) : Math.round(Math.max(Theme.fontSizeMedium * 26, width * 0.42))
            scrollHost: root.scrollHost
            onPageRequested: agent => root.providerRequested(agent)
            onSelectionRequested: next => root.periodRequested(next)
        }
    }
    DataTable {
        width: parent.width
        loading: root.report === null
        placeholders: 2
        opens: true
        columns: [{label: root.tr("Agent")}, {label: root.tr("Tokens"), width: 6}, {label: root.tr("Responses"), width: 6, priority: 2}, {label: root.tr("Prompts"), width: 5.5, priority: 4}, {label: root.tr("Sessions"), width: 5.5, priority: 3}, {label: root.tr("Since"), width: 7.5, priority: 5}, {label: root.tr("Change"), width: 4.4, priority: 1}]
        rows: root.agents.map(agent => {
            const first = root.report?.coverage?.[agent.id]?.first_day ?? "";
            return {id: agent.id, objectName: "aiAgentCard", logo: Ai.agentLogo(agent.id), icon: Ai.agentIcon(agent.id), muted: agent.tokens.total === 0, tag: root.provider === agent.id ? root.tr("In chart") : "",
                note: root.noteOf(agent), noteName: agent.id === "claude" ? "aiClaudeLimits" : "aiCalculatedFlag",
                cells: [Ai.agentName(agent.id), {text: Ai.tokens(agent.tokens.total), value: agent.tokens.total}, {text: Ai.count(agent.responses), value: agent.responses}, {text: Ai.count(agent.prompts), value: agent.prompts}, {text: Ai.count(agent.sessions), value: agent.sessions},
                    {text: first ? Ai.dateLabel(first) : "—", value: first}, {delta: agent.deltas?.tokens ?? null, exact: Ai.change(agent.deltas?.tokens, true)}]};
        })
        onRowClicked: row => root.providerRequested(row.id === root.provider ? "" : row.id)
    }
    Column {
        objectName: "aiImportStatus"
        width: parent.width
        visible: root.status !== null
        spacing: Theme.spacingXS
        SectionTitle {
            width: parent.width
            title: root.tr("Logs read")
            count: root.status?.last_import ? Dates.since(root.status.last_import, new Date(), text => root.tr(text), Qt.locale()) : root.tr("never")
            LinkButton { objectName: "aiScanNow"; iconName: "sync"; iconSize: Theme.iconSizeSmall; busy: root.importing; enabled: !root.importing; text: root.importing ? root.tr("Reading…") : root.tr("Read now"); onClicked: root.scanRequested() }
        }
        DataTable {
            width: parent.width
            columns: [{label: root.tr("Agent")}, {label: root.tr("Logs"), width: 4}, {label: root.tr("Records"), width: 5, priority: 1}, {label: root.tr("Reconstructed"), width: 7.5, priority: 3}, {label: root.tr("Covers"), width: 12.5, priority: 2}]
            rows: (root.status?.providers ?? []).map(source => ({id: source.id, objectName: "aiImportSource", logo: Ai.agentLogo(source.id), icon: Ai.agentIcon(source.id), note: root.problemsOf(source), noteIcon: "warning",
                cells: [Ai.agentName(source.id), {text: Ai.count(source.files?.imported ?? 0), value: source.files?.imported ?? 0}, {text: Ai.count(source.records), value: source.records}, {text: source.derived ? Ai.count(source.derived) : "—", value: source.derived}, {text: source.first_day ? Ai.rangeLabel(source.first_day, source.last_day, "") : "—", value: source.first_day}]}))
        }
    }
}
