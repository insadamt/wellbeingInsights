// Every model used in the period, sortable by any figure; one model opens with its history, tokens and rates.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "AiFormat.js" as Ai
import "AiMeasures.js" as Measures
import "Comparison.js" as Comparison

Column {
    id: root
    objectName: "aiModels"
    property var report: null
    property bool detail: false
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    property var scrollHost: null
    readonly property var current: report?.current ?? null
    readonly property var models: report?.models ?? []
    readonly property real together: Math.max(1, models.reduce((sum, model) => sum + model.tokens.total, 0))
    readonly property real most: Math.max(1, ...models.map(model => model.tokens.total))
    readonly property bool fair: Comparison.hasPercent(report?.comparison_basis, selection.kind)
    signal modelRequested(var entry)
    signal periodRequested(var selection)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    DataTable {
        objectName: "aiModelTable"
        width: parent.width
        visible: !root.detail && (root.models.length > 0 || loading)
        loading: root.report === null
        opens: true
        sortColumn: 1
        columns: [{label: root.tr("Model")}, {label: root.tr("Tokens"), width: 6}, {label: root.tr("Share"), width: 4, priority: 2}, {label: root.tr("Responses"), width: 6, priority: 3}, {label: root.tr("API cost"), width: 8.5, priority: 1}].concat(root.fair ? [{label: root.tr("Change"), width: 4.4, priority: 4}] : [])
        rows: root.models.map(model => ({id: model.provider + "/" + model.model, provider: model.provider, model: model.model, objectName: "aiModelRow", logo: Ai.agentLogo(model.provider), icon: Ai.agentIcon(model.provider), bar: model.tokens.total / root.most,
            note: model.responses_derived ? root.tr("Includes use calculated from older logs") : "", noteIcon: "calculate",
            cells: [model.model, {text: Ai.tokens(model.tokens.total), value: model.tokens.total}, {text: Ai.percent(model.tokens.total / root.together), value: model.tokens.total, dim: true}, {text: Ai.count(model.responses), value: model.responses}, {text: Ai.costCell(model.cost), value: model.cost?.low_micros}, {delta: model.delta_tokens, exact: Ai.change(model.delta_tokens, true)}]}))
        onRowClicked: row => root.modelRequested(row)
    }
    EmptyState { width: parent.width; visible: !root.detail && root.report !== null && root.models.length === 0; iconName: "neurology"; text: root.tr("No model was used in this period") }

    Headline {
        width: parent.width
        visible: root.detail
        leadName: "aiModelMetric_tokens"
        label: Comparison.heading(text => root.tr(text), root.tr("Tokens"), root.selection, root.today, root.firstDay, Qt.locale())
        value: Measures.text(root.current, "tokens")
        number: root.current?.tokens?.total ?? 0
        loading: root.report === null
        period: root.selection.kind
        basis: root.report?.comparison_basis ?? null
        delta: root.report?.deltas?.tokens ?? null
        exact: Measures.exact(delta, "tokens")
        comparison: Comparison.phrase(text => root.tr(text), basis, root.selection.kind, Measures.previous(root.current, delta, "tokens"))
        stats: ["cost", "responses", "sessions"].map(id => Object.assign(Measures.figure(text => root.tr(text), root.report, id), {objectName: "aiModelMetric_" + id}))
    }
    AiHistory { width: parent.width; visible: root.detail && root.report !== null; menuName: "aiModelChartMetric"; offered: ["tokens", "cost", "responses"]; report: root.detail ? root.report : null; selection: root.selection; today: root.today; firstDay: root.firstDay; scrollHost: root.scrollHost; onOpened: next => root.periodRequested(next) }
    AiUsageTable { width: parent.width; visible: root.detail && root.report !== null; tokens: root.current?.tokens ?? null; derived: root.current?.tokens_derived ?? null; cost: root.current?.cost ?? null; rates: root.report?.rates ?? null }
    PatternSections { width: parent.width; report: root.detail ? root.report : null; year: Number((root.report?.period?.start ?? root.today).slice(0, 4)); today: root.today; firstDay: root.firstDay; formatValue: value => Ai.tokens(value); onOpened: next => root.periodRequested(next) }
}
