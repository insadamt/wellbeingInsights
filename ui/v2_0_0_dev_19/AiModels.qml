// AI Activity models: a table ranked by tokens or responses, and one model's history and token table.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Column {
    id: root
    objectName: "aiModels"
    property var report: null
    property string period: "day"
    property bool live: false
    property var scrollHost: null
    property string rankBy: "tokens"
    property string chartMetric: "tokens"
    signal modelRequested(var entry)
    readonly property bool detail: report?.view === "model"
    readonly property var current: report?.current ?? {}
    readonly property var ranked: (report?.models ?? []).slice().sort((a, b) => rankValue(b) - rankValue(a))
    readonly property real rankedTotal: ranked.reduce((sum, entry) => sum + rankValue(entry), 0)
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function rankValue(entry) { return rankBy === "tokens" ? entry.tokens.total : entry.responses; }

    // ===== Ranking =====
    RowLayout {
        width: parent.width
        visible: !root.detail
        spacing: Theme.spacingS
        StyledText { Layout.fillWidth: true; Layout.minimumWidth: 0; text: root.tr("Most used"); font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
        DDropdown {
            objectName: "aiModelRanking"
            Accessible.name: root.tr("Rank models by")
            text: ""
            dropdownWidth: Math.min(150, Math.floor(root.width * 0.43))
            Layout.preferredWidth: dropdownWidth
            alignPopupRight: true
            optionValues: ["tokens", "responses"]
            options: [root.tr("Tokens"), root.tr("Responses")]
            currentValue: root.rankBy
            onValueChanged: value => root.rankBy = value
        }
    }
    StyledText {
        visible: !root.detail && root.ranked.length === 0
        text: root.tr("No model use in this period")
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
    }
    DCard {
        width: parent.width
        visible: !root.detail && root.ranked.length > 0
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: modelTable.implicitHeight + pad * 2
        DataTable {
            id: modelTable
            width: parent.width
            rowsClickable: true
            columns: [{label: root.tr("Model")}, {label: root.tr("Tokens"), width: 5.5}]
                .concat(root.period === "all" ? [] : [{label: root.tr("Change"), width: 5.5, priority: 2}])
                .concat([{label: root.tr("Responses"), width: 6.5, priority: 1}, {label: root.tr("Share"), width: 4.5, priority: 3}])
            rows: root.detail ? [] : root.ranked.map(entry => Object.assign({}, entry, {
                objectName: "aiModelRow", logo: entry.provider === "codex" ? "assets/codex.png" : entry.provider === "claude" ? "assets/claude.svg" : "", icon: Ai.agentIcon(entry.provider),
                flag: entry.responses_derived ? {icon: "calculate", tip: root.tr("Includes calculated from older logs")} : undefined,
                tones: root.period === "all" || !(entry.delta_tokens?.seconds) ? {} : {2: entry.delta_tokens.seconds < 0 ? "decrease" : "increase"},
                cells: [entry.model, Ai.tokens(entry.tokens.total)]
                    .concat(root.period === "all" ? [] : [Ai.percentChange(entry.delta_tokens, root.tr("New"))])
                    .concat([Ai.count(entry.responses), root.rankedTotal > 0 ? Ai.percent(root.rankValue(entry) / root.rankedTotal) : "—"])
            }))
            onRowClicked: row => root.modelRequested(row)
        }
    }

    // ===== One model =====
    Grid {
        id: tiles
        width: parent.width
        visible: root.detail
        columns: width >= 640 ? 4 : width >= 240 ? 2 : 1
        spacing: Theme.spacingM
        Repeater {
            model: [{id: "responses", label: "Responses", icon: "smart_toy"}, {id: "tokens", label: "Tokens", icon: "token"},
                    {id: "sessions", label: "Sessions", icon: "forum"}, {id: "cost", label: "API cost", icon: "payments"}]
            MetricTile {
                required property var modelData
                objectName: "aiModelMetric_" + modelData.id
                width: Math.max(0, (tiles.width - (tiles.columns - 1) * tiles.spacing) / tiles.columns)
                label: root.tr(modelData.label)
                iconName: modelData.icon
                value: modelData.id === "cost" ? (Ai.apiCost(root.current.cost) || "—")
                    : modelData.id === "tokens" ? Ai.tokens(root.current.tokens?.total) : Ai.count(root.current[modelData.id])
                metric: "ai"
                period: root.period
                delta: root.report?.deltas?.[modelData.id] ?? null
                changeText: modelData.id === "cost" ? Ai.costChange(delta) : Ai.change(delta, modelData.id === "tokens")
                omitComparison: root.period === "all"
            }
        }
    }
    UsageChart {
        id: chart
        width: parent.width
        visible: root.detail
        title: ""
        inlineTitle: root.tr("Use over time")
        minimumPlotHeight: width >= 430 ? 150 : 104
        strokeColor: Theme.surfaceText
        metric: "ai"
        period: root.period
        live: root.live && root.detail
        scrollHost: root.scrollHost
        drillDown: false
        measurementFormatter: value => Ai.measure(value, root.chartMetric)
        buckets: root.detail ? Ai.chartBuckets(root.report?.chart, root.chartMetric) : []
        headerControl: DDropdown {
            objectName: "aiModelChartMetric"
            Accessible.name: root.tr("Chart metric")
            text: ""
            width: Math.min(150, chart.width * 0.45)
            dropdownWidth: width
            alignPopupRight: true
            optionValues: ["tokens", "responses", "cost"]
            options: [root.tr("Tokens"), root.tr("Responses"), root.tr("API cost")]
            currentValue: root.chartMetric
            onValueChanged: value => root.chartMetric = value
        }
    }
    AiUsageTable {
        width: parent.width
        visible: root.detail
        tokens: root.current.tokens ?? null
        derived: root.current.tokens_derived ?? null
        cost: root.current.cost ?? null
        rates: root.report?.rates ?? null
    }
}
