// AI Activity by agent: a table of per-agent totals and token change (a row filters the chart), history, and an import status table.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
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
    readonly property var status: report?.status ?? null
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    DCard {
        width: parent.width
        visible: (root.report?.agents ?? []).length > 0
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: agentTable.implicitHeight + pad * 2
        DataTable {
            id: agentTable
            width: parent.width
            rowsClickable: true
            columns: [{label: root.tr("Agent")}, {label: root.tr("Tokens"), width: 5.5}]
                .concat(root.period === "all" ? [] : [{label: root.tr("Change"), width: 5.5, priority: 1}])
                .concat([{label: root.tr("Sessions"), width: 6, priority: 3}, {label: root.tr("Prompts"), width: 6, priority: 4},
                         {label: root.tr("Responses"), width: 6.5, priority: 2}, {label: root.tr("Since"), width: 7.5, priority: 5}])
            rows: (root.report?.agents ?? []).map(agent => {
                const delta = agent.deltas?.tokens ?? null;
                const calculated = [agent.prompts_derived ? Ai.count(agent.prompts_derived) + " " + root.tr("prompts") : "",
                    agent.responses_derived ? Ai.count(agent.responses_derived) + " " + root.tr("responses") : "",
                    agent.tokens_derived?.total ? Ai.tokens(agent.tokens_derived.total) + " " + root.tr("tokens") : ""].filter(part => part);
                const first = root.report?.coverage?.[agent.id]?.first_day ?? "";
                return {
                    objectName: "aiAgentCard", provider: agent.id, logo: agent.id === "codex" ? "assets/codex.png" : agent.id === "claude" ? "assets/claude.svg" : "", icon: Ai.agentIcon(agent.id), muted: agent.tokens.total === 0,
                    flag: agent.id === "claude" ? {icon: "info", objectName: "aiClaudeLimits",
                              tip: root.tr("Claude Code logs omit background requests, and interrupted replies keep only their partial output.")
                                   + (calculated.length ? "\n" + root.tr("Calculated from older logs") + ": " + calculated.join(" · ") : "")}
                        : calculated.length ? {icon: "calculate", tip: root.tr("Calculated from older logs") + ": " + calculated.join(" · ")} : undefined,
                    tones: delta?.percent != null && delta.seconds ? {2: delta.seconds < 0 ? "decrease" : "increase"} : {},
                    cells: [Ai.agentName(agent.id), Ai.tokens(agent.tokens?.total)]
                        .concat(root.period === "all" ? [] : [Ai.percentChange(delta, root.tr("New"))])
                        .concat([Ai.count(agent.sessions), Ai.count(agent.prompts), Ai.count(agent.responses), first ? Ai.dateLabel(first) : "—"])
                };
            })
            onRowClicked: row => root.providerRequested(row.provider === root.provider ? "" : row.provider)
        }
    }

    UsageChart {
        id: chart
        width: parent.width
        title: ""
        inlineTitle: root.tr("Activity over time")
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
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: statusBody.implicitHeight + pad * 2
        Column {
            id: statusBody
            width: parent.width
            spacing: Theme.spacingS
            RowLayout {
                width: parent.width
                spacing: Theme.spacingS
                StyledText { text: root.tr("Import status"); font.weight: Theme.fontWeightMedium }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.status?.last_import ? root.tr("Last read") + " " + Dates.syncLabel(root.status.last_import, Qt.locale()) : root.tr("Not read yet")
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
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
            DataTable {
                width: parent.width
                columns: [{label: root.tr("Source")}, {label: root.tr("Logs"), width: 5}, {label: root.tr("Records"), width: 6, priority: 1},
                          {label: root.tr("Calculated"), width: 7, priority: 3}, {label: root.tr("Covers"), width: 12.5, priority: 2}]
                rows: (root.status?.providers ?? []).map(source => {
                    const files = source.files ?? {};
                    const diagnostics = source.diagnostics ?? {};
                    const excluded = Object.keys(diagnostics).filter(key => key.startsWith("excluded:")).reduce((sum, key) => sum + diagnostics[key], 0);
                    const notes = [
                        excluded ? root.tr("Excluded logs (not local)") + " " + Ai.count(excluded) : "",
                        diagnostics.excluded_rows ? root.tr("Excluded rows (not local)") + " " + Ai.count(diagnostics.excluded_rows) : "",
                        files.skipped ? root.tr("Skipped") + " " + Ai.count(files.skipped) : "",
                        files.unsupported ? root.tr("Unreadable compression") + " " + Ai.count(files.unsupported) : "",
                        diagnostics.malformed_lines ? root.tr("Damaged lines") + " " + Ai.count(diagnostics.malformed_lines) : ""
                    ].filter(part => part);
                    return {
                        objectName: "aiImportSource", logo: source.id === "codex" ? "assets/codex.png" : source.id === "claude" ? "assets/claude.svg" : "", icon: Ai.agentIcon(source.id),
                        flag: notes.length ? {icon: "warning", tip: notes.join("\n")} : undefined,
                        cells: [Ai.agentName(source.id), Ai.count(files.imported ?? 0), Ai.count(source.records),
                                source.derived ? Ai.count(source.derived) : "—",
                                source.first_day ? Ai.rangeLabel(source.first_day, source.last_day, "") : "—"]
                    };
                })
            }
        }
    }
}
