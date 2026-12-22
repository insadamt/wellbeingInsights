// One responsive summary panel with separate headline and supporting metrics.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

Rectangle {
    id: root
    objectName: "wellbeingOverviewSummary"
    property var report: null
    property string selectedMetric: "screen_time"
    property bool appMode: false
    property string period: "day"
    readonly property string metric: report?.metric ?? selectedMetric
    readonly property bool screenTime: metric === "screen_time"
    readonly property string reportPeriod: report?.period ?? period
    readonly property bool allTime: reportPeriod === "all"
    readonly property var current: report?.current ?? null
    readonly property bool observed: !!current && (screenTime || current.observed_days > 0)
    readonly property real padding: Theme.spacingM
    readonly property var headlineEntries: {
        const rows = [{
            label: root.appMode && root.screenTime ? "Total usage" : Dates.metricLabel(root.metric),
            icon: root.screenTime ? "schedule" : root.metric === "openings" ? "open_in_new" : "swap_horiz",
            value: Dates.reportValue(root.report, "total"),
            delta: root.report?.total_delta,
            compare: true
        }];
        if (root.appMode) {
            const share = root.observed && root.current ? Number(root.current.share ?? 0) : null;
            rows.push({
                label: root.screenTime ? "Share of screen time" : root.metric === "openings" ? "Share of openings" : "Share of switches",
                icon: "pie_chart",
                value: share === null ? "—" : share.toLocaleString(Qt.locale(), "f", 1) + "%",
                ratio: share === null ? null : share / 100
            });
        } else if (root.screenTime) rows.push({
            label: "Total app usage", icon: "apps",
            value: root.current ? Dates.compactDuration(root.current.app_usage ?? 0) : "—",
            delta: root.report?.app_usage_delta, compare: true
        });
        return rows;
    }
    readonly property var supportingEntries: {
        if (reportPeriod === "day") return [];
        const entries = [{
            label: "Daily average", icon: "query_stats",
            value: Dates.reportValue(root.report, "average"),
            delta: root.report?.average_delta, compare: true
        }, {
            label: root.screenTime ? "Highest usage" : "Busiest day", icon: "local_fire_department",
            value: root.current?.peak ? Dates.measurement(root.current.peak.active, root.metric) : "—",
            detail: root.current?.peak?.date
                ? Dates.periodLabel({start: root.current.peak.date, end: root.current.peak.date}, "day", Qt.locale())
                : ""
        }];
        if (root.appMode) {
            const days = root.observed && root.current ? Number(root.current.active_days ?? 0) : null;
            const total = root.current?.calendar_days ?? 0;
            entries.push({
                label: "Active days", icon: "event_available",
                value: days === null ? "—" : String(days),
                suffix: days !== null && total > 0 ? I18n.trFor("wellbeingInsights", total === 1 ? "/ %1 day" : "/ %1 days").arg(total) : "",
                ratio: days !== null && total > 0 ? days / total : null
            });
        }
        return entries;
    }

    implicitHeight: body.implicitHeight + padding * 2
    height: implicitHeight
    radius: Theme.cornerRadius
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Theme.withAlpha(Theme.primary, I18n.isRtl ? 0.045 : 0.13) }
        GradientStop { position: 1; color: Theme.withAlpha(Theme.primary, I18n.isRtl ? 0.13 : 0.045) }
    }
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.primary, 0.24)

    component MetricCell: Column {
        id: cell
        required property var entry
        property bool headline: false
        property bool emphasized: false
        spacing: Theme.spacingXS
        Row {
            width: parent.width
            spacing: Theme.spacingXS
            Rectangle {
                id: symbol
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.iconSizeSmall + (cell.headline ? 2 * Theme.spacingXS : 0)
                height: width
                radius: width / 2
                color: cell.headline ? Theme.withAlpha(Theme.primary, 0.14) : "transparent"
                DIcon {
                    anchors.centerIn: parent
                    name: cell.entry.icon
                    size: Theme.iconSizeSmall
                    color: cell.headline ? Theme.primary : Theme.surfaceVariantText
                }
            }
            StyledText {
                width: Math.max(0, parent.width - symbol.width - parent.spacing)
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.trFor("wellbeingInsights", cell.entry.label)
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
        }
        Flow {
            width: parent.width
            spacing: Theme.spacingXS
            StyledText {
                text: cell.entry.value
                width: Math.min(implicitWidth + 2, parent.width)
                wrapMode: Text.Wrap
                color: cell.emphasized ? Theme.primary : Theme.surfaceText
                font.pixelSize: cell.headline ? Theme.fontSizeXXLarge : Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
            }
            StyledText {
                visible: text !== ""
                text: cell.entry.suffix ?? ""
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                height: Theme.fontSizeLarge + Theme.spacingXS
                verticalAlignment: Text.AlignBottom
            }
        }
        DeltaBadge {
            visible: !!cell.entry.compare && !root.allTime
            width: Math.min(singleLineWidth, parent.width)
            metric: root.metric
            delta: cell.entry.delta
            comparison: root.report?.comparison
            period: root.reportPeriod
        }
        StyledText {
            visible: text !== ""
            width: parent.width
            text: cell.entry.detail ?? ""
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
            wrapMode: Text.Wrap
        }
        Rectangle {
            visible: cell.entry.ratio != null
            width: Math.min(parent.width, Theme.fontSizeMedium * 17)
            height: Math.max(3, Theme.outlineWidth * 3)
            radius: height / 2
            color: Theme.withAlpha(Theme.surfaceVariantText, 0.23)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, cell.entry.ratio ?? 0))
                height: parent.height
                radius: parent.radius
                color: Theme.primary
            }
        }
    }

    Column {
        id: body
        x: root.padding
        y: root.padding
        width: Math.max(0, root.width - 2 * root.padding)
        spacing: Theme.spacingM
        Grid {
            id: headlineGrid
            objectName: "wellbeingOverviewSummaryGrid"
            width: parent.width
            spacing: Theme.spacingM
            layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
            columns: root.headlineEntries.length === 2 && width >= Theme.fontSizeMedium * 24 ? 2 : 1
            readonly property real cellWidth: Math.max(0, (width - spacing * (columns - 1)) / columns)
            Repeater {
                model: root.headlineEntries
                MetricCell {
                    required property var modelData
                    required property int index
                    width: headlineGrid.cellWidth
                    entry: modelData
                    headline: true
                    emphasized: index === 0
                }
            }
        }
        Rectangle {
            visible: root.supportingEntries.length > 0
            width: parent.width
            height: Theme.outlineWidth
            color: Theme.withAlpha(Theme.surfaceVariantText, 0.25)
        }
        Grid {
            id: supportingGrid
            objectName: "digitalActivitySupportingMetrics"
            visible: root.supportingEntries.length > 0
            width: parent.width
            spacing: Theme.spacingM
            layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
            columns: Math.max(1, Math.min(root.supportingEntries.length,
                Math.floor((width + spacing) / (Theme.fontSizeMedium * 12 + spacing))))
            readonly property real cellWidth: Math.max(0, (width - spacing * (columns - 1)) / columns)
            Repeater {
                model: root.supportingEntries
                MetricCell {
                    required property var modelData
                    width: supportingGrid.cellWidth
                    entry: modelData
                }
            }
        }
    }
}
