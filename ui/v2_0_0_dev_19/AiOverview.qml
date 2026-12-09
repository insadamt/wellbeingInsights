// AI Activity overview: summary band (tokens lead; sessions, prompts, responses and API cost), history by metric, then agent and token tables.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "Comparison.js" as Comparison

Column {
    id: root
    objectName: "aiOverview"
    property var report: null
    property string period: "day"
    property bool live: false
    property var scrollHost: null
    property string chartMetric: "tokens"
    signal agentRequested(string provider)
    readonly property var current: report?.current ?? {}
    readonly property var agents: report?.agents ?? []
    readonly property real agentTotal: agents.reduce((sum, agent) => sum + agent.tokens.total, 0)
    readonly property var codex: agents.find(agent => agent.id === "codex")
    readonly property string provider: report?.filters?.provider ?? ""
    readonly property var metrics: [
        {id: "sessions", label: "Sessions", icon: "forum"},
        {id: "prompts", label: "Prompts", icon: "chat"},
        {id: "responses", label: "Responses", icon: "smart_toy"},
        {id: "tokens", label: "Tokens", icon: "token"},
        {id: "cost", label: "API cost", icon: "payments"}
    ]
    readonly property var calculated: [
        (current.prompts_derived ?? 0) > 0 ? Ai.count(current.prompts_derived) + " " + tr("prompts") : "",
        (current.responses_derived ?? 0) > 0 ? Ai.count(current.responses_derived) + " " + tr("responses") : "",
        (current.tokens_derived?.total ?? 0) > 0 ? Ai.tokens(current.tokens_derived.total) + " " + tr("tokens") : ""
    ].filter(part => part !== "")
    readonly property real chartCalculated: (report?.chart ?? []).reduce((sum, point) =>
        sum + (chartMetric === "tokens" ? point.tokens_derived ?? 0 : chartMetric === "responses" ? point.responses_derived ?? 0 : 0), 0)
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    function display(id) {
        return id === "cost" ? (Ai.apiCost(current.cost) || "—") : id === "tokens" ? Ai.tokens(current.tokens?.total) : Ai.count(current[id]);
    }
    function changeFor(id, delta) { return id === "cost" ? Ai.costChange(delta) : Ai.change(delta, id === "tokens"); }
    function previousText(id) {
        const delta = report?.deltas?.[id];
        const now = id === "tokens" ? current.tokens?.total : id === "cost" ? current.cost?.low_micros : current[id];
        const before = Comparison.previousValue(now, delta);
        if (before === null) return "";
        return id === "tokens" ? Ai.tokens(before) : id === "cost" ? Ai.usd(before) : Ai.count(before);
    }

    SummaryBand {
        width: parent.width
        leadObjectName: "aiMetric_tokens"
        metric: "ai"
        period: root.period
        basis: root.report?.comparison_basis ?? null
        leadLabel: root.tr("Tokens")
        leadIcon: "token"
        leadValue: root.display("tokens")
        leadDelta: root.report?.deltas?.tokens ?? null
        leadChangeText: root.changeFor("tokens", leadDelta)
        comparisonText: Comparison.phrase(text => root.tr(text), basis, root.period, root.previousText("tokens"))
        trend: (root.report?.trend ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed,
            value: typeof entry.values?.tokens === "object" ? entry.values.tokens?.total ?? 0 : entry.values?.tokens ?? 0}))
        formatTrendValue: value => Ai.tokens(value)
        metrics: root.metrics.filter(item => item.id !== "tokens").map(item => ({
            objectName: "aiMetric_" + item.id, label: root.tr(item.label), value: root.display(item.id),
            delta: root.report?.deltas?.[item.id] ?? null, changeText: root.changeFor(item.id, root.report?.deltas?.[item.id] ?? null)}))
    }
    RowLayout {
        objectName: "aiCalculatedNote"
        width: parent.width
        visible: root.calculated.length > 0
        spacing: Theme.spacingS
        DIcon { name: "calculate"; size: Theme.iconSizeSmall; color: Theme.withAlpha(Theme.surfaceText, 0.62) }
        StyledText {
            Layout.fillWidth: true
            text: root.tr("Calculated from older logs") + ": " + root.calculated.join(" · ")
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }

    UsageChart {
        id: chart
        width: parent.width
        title: ""
        inlineTitle: root.tr("Activity over time")
        footerValue: root.chartCalculated > 0 ? root.tr("Includes calculated") + " · "
            + (root.chartMetric === "tokens" ? Ai.tokens(root.chartCalculated) : Ai.count(root.chartCalculated)) : ""
        minimumPlotHeight: width >= 430 ? 150 : 104
        strokeColor: Theme.surfaceText
        metric: "ai"
        period: root.period
        live: root.live
        scrollHost: root.scrollHost
        drillDown: false
        measurementFormatter: value => Ai.measure(value, root.chartMetric)
        buckets: Ai.chartBuckets(root.report?.chart, root.chartMetric)
        headerControl: DDropdown {
            objectName: "aiChartMetric"
            Accessible.name: root.tr("Chart metric")
            text: ""
            width: Math.min(150, chart.width * 0.45)
            dropdownWidth: width
            alignPopupRight: true
            optionValues: root.metrics.map(item => item.id).reverse()
            options: root.metrics.map(item => root.tr(item.label)).reverse()
            currentValue: root.chartMetric
            onValueChanged: value => root.chartMetric = value
        }
    }

    DCard {
        objectName: "aiAgentSplit"
        width: parent.width
        visible: root.provider === ""
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: agentTable.implicitHeight + pad * 2
        DataTable {
            id: agentTable
            width: parent.width
            title: root.tr("By agent")
            rowsClickable: true
            columns: [{label: ""}, {label: root.tr("Tokens"), width: 5.5}, {label: root.tr("Share"), width: 4.5, priority: 1},
                      {label: root.tr("Responses"), width: 6.5, priority: 2}, {label: root.tr("Sessions"), width: 6, priority: 3}]
            rows: root.agents.map(agent => ({
                objectName: "aiAgentRow", provider: agent.id, icon: Ai.agentIcon(agent.id), muted: agent.tokens.total === 0,
                cells: [Ai.agentName(agent.id), Ai.tokens(agent.tokens.total),
                        root.agentTotal > 0 ? Ai.percent(agent.tokens.total / root.agentTotal) : "—",
                        Ai.count(agent.responses), Ai.count(agent.sessions)]
            }))
            onRowClicked: row => root.agentRequested(row.provider)
        }
    }

    AiUsageTable {
        width: parent.width
        tokens: root.current.tokens ?? null
        derived: root.current.tokens_derived ?? null
        cost: root.current.cost ?? null
        codexIncluded: root.provider !== "claude" && (root.codex?.responses ?? 0) > 0
    }
}
