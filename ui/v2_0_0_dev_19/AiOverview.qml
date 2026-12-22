// AI use of a period: tokens and what they would cost, history of any measure, and the split by agent and token type.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "AiFormat.js" as Ai
import "AiMeasures.js" as Measures
import "Comparison.js" as Comparison

Column {
    id: root
    objectName: "aiOverview"
    property var report: null
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    property var scrollHost: null
    readonly property var current: report?.current ?? null
    readonly property string provider: report?.filters?.provider ?? ""
    readonly property var agents: report?.agents ?? []
    readonly property real together: agents.reduce((sum, agent) => sum + agent.tokens.total, 0)
    readonly property bool fair: Comparison.hasPercent(report?.comparison_basis, selection.kind)
    readonly property string calculated: [current?.prompts_derived ? tr("%1 prompts").arg(Ai.count(current.prompts_derived)) : "", current?.responses_derived ? tr("%1 responses").arg(Ai.count(current.responses_derived)) : "",
        current?.tokens_derived?.total ? tr("%1 tokens").arg(Ai.tokens(current.tokens_derived.total)) : ""].filter(part => part).join(", ")
    signal agentRequested(string provider)
    signal periodRequested(var selection)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    Headline {
        width: parent.width
        leadName: "aiMetric_tokens"
        label: Comparison.heading(text => root.tr(text), root.tr("Tokens"), root.selection, root.today, root.firstDay, Qt.locale())
        note: root.calculated ? root.tr("Includes %1 calculated from older logs.").arg(root.calculated) : ""
        value: Measures.text(root.current, "tokens")
        number: root.current?.tokens?.total ?? 0
        loading: root.report === null
        period: root.selection.kind
        basis: root.report?.comparison_basis ?? null
        delta: root.report?.deltas?.tokens ?? null
        exact: Measures.exact(delta, "tokens")
        comparison: Comparison.phrase(text => root.tr(text), basis, root.selection.kind, Measures.previous(root.current, delta, "tokens"))
        stats: ["cost", "responses", "prompts", "sessions"].map(id => Measures.figure(text => root.tr(text), root.report, id))
    }
    AiHistory { width: parent.width; visible: root.report !== null; report: root.report; selection: root.selection; today: root.today; firstDay: root.firstDay; scrollHost: root.scrollHost; onOpened: next => root.periodRequested(next) }
    Column {
        objectName: "aiAgentSplit"
        width: parent.width
        visible: root.report !== null && root.provider === ""
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("By agent") }
        DataTable {
            width: parent.width
            opens: true
            columns: [{label: root.tr("Agent")}, {label: root.tr("Tokens"), width: 6}, {label: root.tr("Share"), width: 4, priority: 1}, {label: root.tr("Responses"), width: 6, priority: 3}, {label: root.tr("Sessions"), width: 5.5, priority: 4}].concat(root.fair ? [{label: root.tr("Change"), width: 4.4, priority: 2}] : [])
            rows: root.agents.map(agent => ({id: agent.id, objectName: "aiAgentRow", logo: Ai.agentLogo(agent.id), icon: Ai.agentIcon(agent.id), muted: agent.tokens.total === 0, bar: root.together > 0 ? agent.tokens.total / root.together : 0,
                cells: [Ai.agentName(agent.id), {text: Ai.tokens(agent.tokens.total), value: agent.tokens.total}, {text: root.together > 0 ? Ai.percent(agent.tokens.total / root.together) : "—", value: agent.tokens.total, dim: true},
                    {text: Ai.count(agent.responses), value: agent.responses}, {text: Ai.count(agent.sessions), value: agent.sessions}, {delta: agent.deltas?.tokens ?? null, exact: Ai.change(agent.deltas?.tokens, true)}]}))
            onRowClicked: row => root.agentRequested(row.id)
        }
    }
    AiUsageTable {
        width: parent.width
        visible: root.report !== null
        tokens: root.current?.tokens ?? null
        derived: root.current?.tokens_derived ?? null
        cost: root.current?.cost ?? null
        codexIncluded: root.provider !== "claude" && (root.agents.find(agent => agent.id === "codex")?.responses ?? 0) > 0
    }
    PatternSections { width: parent.width; report: root.report; year: Number((root.report?.period?.start ?? root.today).slice(0, 4)); today: root.today; firstDay: root.firstDay; formatValue: value => Ai.tokens(value); onOpened: next => root.periodRequested(next) }
}
