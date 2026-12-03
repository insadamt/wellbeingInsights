// Network totals, sampled rates and rankings using the shared metric tiles, chart and DMS rows.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format

Column {
    id: root
    property var report: null
    property string period: "day"
    property bool live: false
    property var scrollHost: null
    property int direction: 0
    signal historyRequested(string type, string identifier)
    readonly property var current: report?.current ?? {}
    readonly property var rates: [
        { label: I18n.trFor("wellbeingInsights", "Live"), icon: "speed", values: report?.live },
        { label: I18n.trFor("wellbeingInsights", "Average"), icon: "show_chart",
          values: current.observed_ms ? [current.rx * 1000 / current.observed_ms, current.tx * 1000 / current.observed_ms] : null },
        { label: I18n.trFor("wellbeingInsights", "Peak"), icon: "trending_up", values: [current.peak_rx, current.peak_tx] }
    ]
    spacing: Theme.spacingM

    Grid {
        id: totals
        width: parent.width
        columns: 2
        spacing: Theme.spacingS
        Repeater {
            model: [
                { label: I18n.trFor("wellbeingInsights", "Received"), icon: "download", value: root.current.rx, delta: root.report?.delta_rx },
                { label: I18n.trFor("wellbeingInsights", "Sent"), icon: "upload", value: root.current.tx, delta: root.report?.delta_tx }
            ]
            MetricTile {
                required property var modelData
                width: (totals.width - totals.spacing) / 2
                label: modelData.label
                iconName: modelData.icon
                value: Format.bytes(modelData.value)
                delta: modelData.delta
                changeText: Format.change(delta)
                period: root.period
                neutralDelta: true
                omitComparison: root.period === "all"
            }
        }
    }
    Grid {
        id: rates
        width: parent.width
        columns: width < Theme.fontSizeMedium * 36 ? 1 : 3
        spacing: Theme.spacingS
        Repeater {
            model: root.rates
            DCard {
                id: rateCard
                required property var modelData
                width: (rates.width - (rates.columns - 1) * rates.spacing) / rates.columns
                implicitHeight: rateContent.implicitHeight + pad * 2
                pad: Theme.spacingS
                color: Theme.surfaceContainerHigh
                border.width: Theme.outlineWidth
                border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
                Column {
                    id: rateContent
                    width: parent.width
                    spacing: Theme.spacingXS
                    StyledText {
                        width: parent.width
                        text: rateCard.modelData.label
                        font.weight: Theme.fontWeightMedium
                    }
                    StyledText {
                        width: parent.width
                        text: Format.pair(rateCard.modelData.values?.[0], rateCard.modelData.values?.[1], true)
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
    DButtonGroup {
        width: parent.width
        maximumWidth: width
        model: [I18n.trFor("wellbeingInsights", "Received"), I18n.trFor("wellbeingInsights", "Sent")]
        size: "small"
        currentIndex: root.direction
        onSelectionChanged: (index, selected) => { if (selected) root.direction = index; }
    }
    UsageChart {
        width: parent.width
        title: I18n.trFor("wellbeingInsights", "Traffic over time")
        metric: "network"
        period: root.period
        live: root.live
        scrollHost: root.scrollHost
        drillDown: false
        measurementFormatter: value => Format.bytes(value)
        buckets: (root.report?.chart ?? []).map(bucket => {
            const value = root.direction ? bucket.tx : bucket.rx;
            return Object.assign({}, bucket, {seconds: value ?? 0, observed_days: value === null ? 0 : 1});
        })
    }
    StyledText {
        text: I18n.trFor("wellbeingInsights", "Top networks")
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
    }
    StyledText {
        visible: !(root.report?.rankings?.length)
        text: I18n.trFor("wellbeingInsights", "No measured Wi-Fi traffic")
        color: Theme.surfaceVariantText
    }
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: root.report?.rankings ?? []
            NetworkRow {
                required property var modelData
                width: parent.width
                label: modelData.name
                iconName: modelData.icon
                value: Format.pair(modelData.rx, modelData.tx)
                actionable: true
                onClicked: root.historyRequested(modelData.type, modelData.id)
            }
        }
    }
}
