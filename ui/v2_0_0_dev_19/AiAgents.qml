// Each agent's use beside the other, the history of one or both, and how much of their logs has been read.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "Comparison.js" as Comparison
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
    readonly property var status: report?.status ?? null
    readonly property var agents: report?.agents ?? []
    readonly property real most: Math.max(1, ...agents.map(agent => agent.tokens.total))
    readonly property bool fair: Comparison.hasPercent(report?.comparison_basis, selection.kind)
    signal providerRequested(string provider)
    signal scanRequested()
    signal periodRequested(var selection)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function noteOf(agent) {
        const calculated = [agent.prompts_derived ? tr("%1 prompts").arg(Ai.count(agent.prompts_derived)) : "", agent.responses_derived ? tr("%1 responses").arg(Ai.count(agent.responses_derived)) : "", agent.tokens_derived?.total ? tr("%1 tokens").arg(Ai.tokens(agent.tokens_derived.total)) : ""].filter(part => part).join(", ");
        return [agent.id === "claude" ? tr("Claude Code logs leave out background requests, and an interrupted reply keeps only what was written.") : "", calculated ? tr("Calculated from older logs: %1.").arg(calculated) : ""].filter(part => part).join("\n");
    }
    function problemsOf(source) {
        const files = source.files ?? {}, found = source.diagnostics ?? {};
        const excluded = Object.keys(found).filter(key => key.startsWith("excluded:")).reduce((sum, key) => sum + found[key], 0);
        return [[excluded, "%1 logs left out because they are not from this device"], [found.excluded_rows, "%1 entries left out because they are not from this device"], [files.skipped, "%1 logs skipped"],
            [files.unsupported, "%1 logs with a compression that cannot be read"], [found.malformed_lines, "%1 damaged lines"]].filter(([count]) => count > 0).map(([count, text]) => tr(text).arg(Ai.count(count))).join("\n");
    }
    DataTable {
        width: parent.width
        loading: root.report === null
        placeholders: 2
        opens: true
        columns: [{label: root.tr("Agent")}, {label: root.tr("Tokens"), width: 6}].concat(root.fair ? [{label: root.tr("Change"), width: 4.4, priority: 1}] : [])
            .concat([{label: root.tr("Responses"), width: 6, priority: 2}, {label: root.tr("Prompts"), width: 5.5, priority: 4}, {label: root.tr("Sessions"), width: 5.5, priority: 3}, {label: root.tr("Since"), width: 7.5, priority: 5}])
        rows: root.agents.map(agent => {
            const first = root.report?.coverage?.[agent.id]?.first_day ?? "";
            return {id: agent.id, objectName: "aiAgentCard", logo: Ai.agentLogo(agent.id), icon: Ai.agentIcon(agent.id), muted: agent.tokens.total === 0, bar: agent.tokens.total / root.most, tag: root.provider === agent.id ? root.tr("In chart") : "",
                note: root.noteOf(agent), noteName: agent.id === "claude" ? "aiClaudeLimits" : "aiCalculatedFlag",
                cells: [Ai.agentName(agent.id), {text: Ai.tokens(agent.tokens.total), value: agent.tokens.total}].concat(root.fair ? [{delta: agent.deltas?.tokens ?? null, exact: Ai.change(agent.deltas?.tokens, true)}] : [])
                    .concat([{text: Ai.count(agent.responses), value: agent.responses}, {text: Ai.count(agent.prompts), value: agent.prompts}, {text: Ai.count(agent.sessions), value: agent.sessions}, {text: first ? Ai.dateLabel(first) : "—", value: first}])};
        })
        onRowClicked: row => root.providerRequested(row.id === root.provider ? "" : row.id)
    }
    AiHistory { width: parent.width; visible: root.report !== null; menuName: "aiAgentsChartMetric"; offered: ["tokens", "responses", "prompts", "sessions"]; report: root.report; selection: root.selection; today: root.today; firstDay: root.firstDay; scrollHost: root.scrollHost; onOpened: next => root.periodRequested(next) }
    Column {
        objectName: "aiImportStatus"
        width: parent.width
        visible: root.status !== null
        spacing: Theme.spacingXS
        SectionTitle {
            width: parent.width
            title: root.tr("Logs read")
            count: root.status?.last_import ? Dates.since(root.status.last_import, new Date(), text => root.tr(text), Qt.locale()) : root.tr("never")
            DButton { objectName: "aiScanNow"; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXXS; iconName: "sync"; iconSize: Theme.iconSizeSmall; busy: root.importing; enabled: !root.importing; text: root.importing ? root.tr("Reading…") : root.tr("Read now"); onClicked: root.scanRequested() }
        }
        DataTable {
            width: parent.width
            columns: [{label: root.tr("Agent")}, {label: root.tr("Logs"), width: 5}, {label: root.tr("Records"), width: 6, priority: 1}, {label: root.tr("Calculated"), width: 6.5, priority: 3}, {label: root.tr("Covers"), width: 12.5, priority: 2}]
            rows: (root.status?.providers ?? []).map(source => ({id: source.id, objectName: "aiImportSource", logo: Ai.agentLogo(source.id), icon: Ai.agentIcon(source.id), note: root.problemsOf(source), noteIcon: "warning",
                cells: [Ai.agentName(source.id), {text: Ai.count(source.files?.imported ?? 0), value: source.files?.imported ?? 0}, {text: Ai.count(source.records), value: source.records}, {text: source.derived ? Ai.count(source.derived) : "—", value: source.derived}, {text: source.first_day ? Ai.rangeLabel(source.first_day, source.last_day, "") : "—", value: source.first_day}]}))
        }
    }
}
