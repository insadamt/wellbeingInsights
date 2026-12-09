// AI Activity overview: period totals and the estimated API cost as KPI tiles with neutral comparisons,
// history by metric (cost included), agent split, cost and tokens.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Column {
    id: root
    objectName: "aiOverview"
    property var report: null
    property string period: "day"
    property bool live: false
    property var scrollHost: null
    property color increaseColor: Theme.primary
    property color decreaseColor: Theme.primary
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

    Grid {
        id: tiles
        width: parent.width
        columns: width >= 760 ? 5 : width >= 480 ? 3 : width >= 240 ? 2 : 1
        spacing: Theme.spacingM
        Repeater {
            model: root.metrics
            MetricTile {
                required property var modelData
                objectName: "aiMetric_" + modelData.id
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
                increaseColor: root.increaseColor
                decreaseColor: root.decreaseColor
            }
        }
    }
    RowLayout {
        objectName: "aiCalculatedNote"
        width: parent.width
        visible: root.calculated.length > 0
        spacing: Theme.spacingS
        DIcon { name: "calculate"; size: Theme.iconSizeSmall; color: Theme.surfaceVariantText }
        StyledText {
            Layout.fillWidth: true
            text: root.tr("Calculated from older logs") + ": " + root.calculated.join(" · ")
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }

    UsageChart {
        id: chart
        width: parent.width
        title: ""
        inlineTitle: root.tr("Activity over time")
        footerLabel: root.tr(Ai.aggregation(root.report?.chart, root.period))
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
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: split.implicitHeight + pad * 2
        Column {
            id: split
            width: parent.width
            spacing: Theme.spacingM
            StyledText { text: root.tr("By agent"); color: Theme.surfaceText; font.weight: Theme.fontWeightMedium }
            Repeater {
                model: root.agents
                MouseArea {
                    id: agentRow
                    required property var modelData
                    readonly property real share: root.agentTotal > 0 ? modelData.tokens.total / root.agentTotal : 0
                    objectName: "aiAgentRow"
                    width: split.width
                    height: agentContent.implicitHeight
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: Ai.agentName(modelData.id) + ", " + Ai.tokens(modelData.tokens.total)
                    onClicked: root.agentRequested(modelData.id)
                    RowLayout {
                        id: agentContent
                        width: parent.width
                        spacing: Theme.spacingS
                        Rectangle {
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30
                            radius: Math.min(Theme.cornerRadius, 8)
                            color: Theme.withAlpha(Theme.surfaceText, 0.10)
                            DIcon { anchors.centerIn: parent; name: Ai.agentIcon(agentRow.modelData.id); size: Theme.iconSizeSmall; color: Theme.surfaceText }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: Theme.spacingXS
                            RowLayout {
                                Layout.fillWidth: true
                                StyledText { Layout.fillWidth: true; Layout.minimumWidth: 0; text: Ai.agentName(agentRow.modelData.id); elide: Text.ElideRight }
                                StyledText { text: Ai.tokens(agentRow.modelData.tokens.total); color: Theme.surfaceText }
                            }
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 4
                                radius: 2; color: Theme.withAlpha(Theme.outline, 0.32)
                                Rectangle { width: parent.width * agentRow.share; height: parent.height; radius: 2; color: Theme.surfaceText }
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: Ai.count(agentRow.modelData.responses) + " " + root.tr("responses") + " · "
                                    + Ai.count(agentRow.modelData.sessions) + " " + root.tr("sessions")
                                    + (root.agentTotal > 0 ? " · " + Ai.percent(agentRow.share) : "")
                                color: Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeSmall
                                elide: Text.ElideRight
                            }
                        }
                        DIcon { name: "chevron_right"; size: Theme.iconSizeSmall; color: Theme.surfaceVariantText }
                    }
                }
            }
        }
    }

    // Cost beside tokens when there is room: both use the same shades per token type.
    Grid {
        id: usage
        readonly property real cellWidth: (width - (columns - 1) * spacing) / columns
        width: parent.width
        columns: width >= 760 && (root.current.cost ?? null) !== null ? 2 : 1
        spacing: Theme.spacingM
        AiApiCost {
            width: usage.cellWidth
            visible: cost !== null
            cost: root.current.cost ?? null
        }
        AiTokenBreakdown {
            width: usage.cellWidth
            tokens: root.current.tokens ?? null
            derived: root.current.tokens_derived ?? null
            codexIncluded: root.provider !== "claude" && (root.codex?.responses ?? 0) > 0
        }
    }
}
