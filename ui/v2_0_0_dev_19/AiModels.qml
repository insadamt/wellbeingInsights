// AI Activity models: ranking by tokens or responses, and one model's history and token breakdown.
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
    property color increaseColor: Theme.primary
    property color decreaseColor: Theme.primary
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
        color: Theme.surfaceVariantText
    }
    Repeater {
        model: root.detail ? [] : root.ranked
        DCard {
            id: row
            required property int index
            required property var modelData
            readonly property real fraction: root.rankedTotal > 0 ? root.rankValue(modelData) / root.rankedTotal : 0
            objectName: "aiModelRow"
            width: root.width
            color: Theme.surfaceContainerHigh
            border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
            clickable: true
            pad: Theme.spacingM
            implicitHeight: rowContent.implicitHeight + pad * 2
            Accessible.role: Accessible.Button
            Accessible.name: "#" + (index + 1) + ", " + modelData.model + ", " + Ai.tokens(modelData.tokens.total)
            onClicked: root.modelRequested(modelData)
            RowLayout {
                id: rowContent
                width: parent.width
                spacing: Theme.spacingS
                StyledText { visible: row.width >= 380; text: "#" + (row.index + 1); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
                Rectangle {
                    Layout.preferredWidth: 34; Layout.preferredHeight: 34
                    radius: Math.min(Theme.cornerRadius, 9); color: Theme.withAlpha(Theme.surfaceText, 0.10)
                    DIcon { anchors.centerIn: parent; name: Ai.agentIcon(row.modelData.provider); size: Theme.iconSizeMedium; color: Theme.surfaceText }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Theme.spacingXS
                    StyledText { Layout.fillWidth: true; Layout.minimumWidth: 0; text: row.modelData.model; textFormat: Text.PlainText; elide: Text.ElideRight }
                    StyledText {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: Ai.agentName(row.modelData.provider) + (row.modelData.responses_derived ? " · " + root.tr("includes calculated") : "")
                        color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spacingS
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 4
                            radius: 2; color: Theme.withAlpha(Theme.outline, 0.32)
                            Rectangle { width: parent.width * row.fraction; height: parent.height; radius: 2; color: Theme.surfaceText }
                        }
                        StyledText { text: root.rankedTotal ? Ai.percent(row.fraction) : "—"; color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
                    }
                }
                // The ranked figure leads, with its comparison beside it as in Network lists; the other figure is secondary.
                Column {
                    Layout.maximumWidth: row.width * 0.55
                    spacing: Theme.spacingXS
                    Row {
                        objectName: "aiModelRankedValue"
                        anchors.right: parent.right
                        spacing: Theme.spacingS
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.rankBy === "tokens" ? Ai.tokens(row.modelData.tokens.total) + " " + root.tr("tokens")
                                : Ai.count(row.modelData.responses) + " " + root.tr("responses")
                            width: Math.min(implicitWidth, row.width * 0.55 - (modelBadge.visible ? modelBadge.width + Theme.spacingS : 0))
                            color: Theme.surfaceText
                            font.weight: Theme.fontWeightMedium
                            elide: Text.ElideRight
                        }
                        DeltaBadge {
                            id: modelBadge
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(singleLineWidth, row.width * 0.3)
                            visible: root.period !== "all" && root.rankBy === "tokens"
                            period: root.period
                            delta: row.modelData.delta_tokens
                            changeText: Ai.change(delta, true)
                            increaseColor: root.increaseColor
                            decreaseColor: root.decreaseColor
                        }
                    }
                    StyledText {
                        anchors.right: parent.right
                        text: root.rankBy === "tokens" ? Ai.count(row.modelData.responses) + " " + root.tr("responses")
                            : Ai.tokens(row.modelData.tokens.total) + " " + root.tr("tokens")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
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
                increaseColor: root.increaseColor
                decreaseColor: root.decreaseColor
            }
        }
    }
    UsageChart {
        id: chart
        width: parent.width
        visible: root.detail
        title: ""
        inlineTitle: root.tr("Use over time")
        footerLabel: root.tr(Ai.aggregation(root.report?.chart, root.period))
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
    // Cost beside tokens when there is room: both use the same shades per token type.
    Grid {
        id: usage
        readonly property real cellWidth: (width - (columns - 1) * spacing) / columns
        width: parent.width
        visible: root.detail
        columns: width >= 760 && (root.current.cost ?? null) !== null ? 2 : 1
        spacing: Theme.spacingM
        AiApiCost {
            width: usage.cellWidth
            visible: cost !== null
            cost: root.current.cost ?? null
            rates: root.report?.rates ?? null
        }
        AiTokenBreakdown {
            width: usage.cellWidth
            tokens: root.current.tokens ?? null
            derived: root.current.tokens_derived ?? null
        }
    }
}
