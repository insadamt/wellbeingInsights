// AI Activity by agent: per-agent totals and comparisons, history for one or all agents, and import status.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "Comparison.js" as Comparison
import "Presentation.js" as Dates

Column {
    id: root
    objectName: "aiAgents"
    property var report: null
    property string period: "day"
    property bool live: false
    property var scrollHost: null
    property string provider: ""
    property bool importing: false
    property string chartMetric: "responses"
    signal providerRequested(string provider)
    signal scanRequested()
    readonly property var metrics: [
        {id: "sessions", label: "Sessions"},
        {id: "prompts", label: "Prompts"},
        {id: "responses", label: "Responses"},
        {id: "tokens", label: "Tokens"}
    ]
    readonly property var status: report?.status ?? null
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function value(entry, id) { return id === "tokens" ? Ai.tokens(entry?.tokens?.total) : Ai.count(entry?.[id]); }

    Repeater {
        model: root.report?.agents ?? []
        SummaryBand {
            id: card
            required property var modelData
            readonly property var coverage: root.report?.coverage?.[modelData.id] ?? {}
            readonly property var tokenDelta: modelData.deltas?.tokens ?? null
            readonly property string previousTokens: {
                const before = Comparison.previousValue(modelData.tokens?.total, tokenDelta);
                return before === null ? "" : Ai.tokens(before);
            }
            objectName: "aiAgentCard"
            width: root.width
            metric: "ai"
            period: root.period
            basis: root.report?.comparison_basis ?? null
            leadLabel: Ai.agentName(modelData.id) + " · " + root.tr("Tokens")
            leadIcon: Ai.agentIcon(modelData.id)
            leadValue: root.value(modelData, "tokens")
            leadDelta: tokenDelta
            leadChangeText: Ai.change(tokenDelta, true)
            comparisonText: Comparison.phrase(text => root.tr(text), basis, root.period, previousTokens)
            accessory: Component {
                StyledText {
                    text: card.coverage.first_day ? root.tr("Since") + " " + card.coverage.first_day : root.tr("No history")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
            metrics: root.metrics.filter(item => item.id !== "tokens").map(item => ({
                label: root.tr(item.label), value: root.value(card.modelData, item.id),
                delta: card.modelData.deltas?.[item.id] ?? null, changeText: Ai.change(card.modelData.deltas?.[item.id] ?? null, false)}))
            footer: Component {
                Column {
                    spacing: Theme.spacingXS
                    StyledText {
                        width: parent.width
                        visible: (card.modelData.responses_derived ?? 0) > 0 || (card.modelData.prompts_derived ?? 0) > 0
                        text: root.tr("Calculated from older logs") + ": " + [
                            card.modelData.prompts_derived ? Ai.count(card.modelData.prompts_derived) + " " + root.tr("prompts") : "",
                            card.modelData.responses_derived ? Ai.count(card.modelData.responses_derived) + " " + root.tr("responses") : "",
                            card.modelData.tokens_derived?.total ? Ai.tokens(card.modelData.tokens_derived.total) + " " + root.tr("tokens") : ""
                        ].filter(part => part).join(" · ")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        objectName: "aiClaudeLimits"
                        width: parent.width
                        visible: card.modelData.id === "claude"
                        text: root.tr("Claude Code logs omit background requests, and interrupted replies keep only their partial output.")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }

    UsageChart {
        id: chart
        width: parent.width
        title: ""
        inlineTitle: root.tr("Activity over time")
        footerLabel: root.tr(Ai.aggregation(root.report?.chart, root.period))
        minimumPlotHeight: width >= 430 ? 150 : 104
        strokeColor: Theme.surfaceText
        metric: "ai"
        period: root.period
        live: root.live
        scrollHost: root.scrollHost
        drillDown: false
        measurementFormatter: value => root.chartMetric === "tokens" ? Ai.tokens(value) : Ai.count(value)
        buckets: Ai.chartBuckets(root.report?.chart, root.chartMetric)
        headerControl: Row {
            spacing: Theme.spacingS
            width: agentChoice.width + metricChoice.width + spacing
            DDropdown {
                id: agentChoice
                objectName: "aiChartAgent"
                Accessible.name: root.tr("Agent")
                text: ""
                emptyText: root.tr("All agents")
                width: Math.min(150, chart.width * 0.3)
                dropdownWidth: width
                optionValues: ["", "codex", "claude"]
                options: [root.tr("All agents"), Ai.agentName("codex"), Ai.agentName("claude")]
                currentValue: root.provider
                onValueChanged: value => root.providerRequested(value)
            }
            DDropdown {
                id: metricChoice
                objectName: "aiAgentsChartMetric"
                Accessible.name: root.tr("Chart metric")
                text: ""
                width: Math.min(130, chart.width * 0.26)
                dropdownWidth: width
                alignPopupRight: true
                optionValues: ["responses", "tokens", "prompts", "sessions"]
                options: [root.tr("Responses"), root.tr("Tokens"), root.tr("Prompts"), root.tr("Sessions")]
                currentValue: root.chartMetric
                onValueChanged: value => root.chartMetric = value
            }
        }
    }

    DCard {
        objectName: "aiImportStatus"
        width: parent.width
        color: Theme.surfaceContainerHigh
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: statusBody.implicitHeight + pad * 2
        Column {
            id: statusBody
            width: parent.width
            spacing: Theme.spacingM
            RowLayout {
                width: parent.width
                spacing: Theme.spacingS
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Theme.spacingXS
                    StyledText { text: root.tr("Import status"); font.weight: Theme.fontWeightMedium }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.status?.last_import ? root.tr("Last read") + " " + Dates.syncLabel(root.status.last_import, Qt.locale()) : root.tr("Not read yet")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }
                DButton {
                    objectName: "aiScanNow"
                    text: root.importing ? root.tr("Reading…") : root.tr("Read logs now")
                    iconName: "sync"
                    variant: "tonal"
                    buttonHeight: Theme.buttonHeightXS
                    enabled: !root.importing
                    onClicked: root.scanRequested()
                }
            }
            Repeater {
                model: root.status?.providers ?? []
                Column {
                    id: source
                    required property var modelData
                    readonly property var files: modelData.files ?? {}
                    readonly property var notes: {
                        const diagnostics = modelData.diagnostics ?? {};
                        const excluded = Object.keys(diagnostics).filter(key => key.startsWith("excluded:")).reduce((sum, key) => sum + diagnostics[key], 0);
                        return [
                            excluded ? root.tr("Excluded logs (not local)") + " " + Ai.count(excluded) : "",
                            diagnostics.excluded_rows ? root.tr("Excluded rows (not local)") + " " + Ai.count(diagnostics.excluded_rows) : "",
                            files.skipped ? root.tr("Skipped") + " " + Ai.count(files.skipped) : "",
                            files.unsupported ? root.tr("Unreadable compression") + " " + Ai.count(files.unsupported) : "",
                            diagnostics.malformed_lines ? root.tr("Damaged lines") + " " + Ai.count(diagnostics.malformed_lines) : ""
                        ].filter(part => part);
                    }
                    objectName: "aiImportSource"
                    width: statusBody.width
                    spacing: Theme.spacingXS
                    StyledText { width: parent.width; text: Ai.agentName(source.modelData.id); elide: Text.ElideRight }
                    StyledText {
                        width: parent.width
                        text: Ai.count(source.files.imported ?? 0) + " " + root.tr("logs") + " · "
                            + Ai.count(source.modelData.records) + " " + root.tr("records")
                            + (source.modelData.derived ? " (" + Ai.count(source.modelData.derived) + " " + root.tr("calculated") + ")" : "")
                            + (source.modelData.first_day ? " · " + Ai.dateRange(source.modelData.first_day, source.modelData.last_day) : "")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        width: parent.width
                        visible: source.notes.length > 0
                        text: source.notes.join(" · ")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
