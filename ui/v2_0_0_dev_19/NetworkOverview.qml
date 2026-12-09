// Native Network dashboard: measured traffic, transfer rates, trend and directional rankings.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format

Column {
    id: root
    objectName: "networkOverviewDashboard"
    property var report: null
    property string period: "day"
    property bool live: false
    property var scrollHost: null
    property int direction: 0
    property string rankMetric: "rx"
    signal historyRequested(string type, string identifier)
    readonly property var current: report?.current ?? {}
    readonly property var trend: report?.chart ?? []
    readonly property real total: (current.rx ?? 0) + (current.tx ?? 0)
    readonly property real receivedShare: total > 0 ? current.rx / total : 0
    readonly property real bucketPeak: trend.reduce((max, bucket) => Math.max(max, bucket[direction ? "tx" : "rx"] ?? 0), 0)
    readonly property var names: [tr("Received"), tr("Sent")]
    readonly property var rankings: report?.rankings ?? []
    readonly property real rankedTotal: rankings.reduce((sum, entry) => sum + (entry[rankMetric] ?? 0), 0)
    readonly property var ranked: rankings.slice().sort((a, b) => (b[rankMetric] ?? 0) - (a[rankMetric] ?? 0)).slice(0, 20)
    readonly property color muted: Theme.surfaceVariantText
    readonly property color line: Theme.withAlpha(Theme.outline, 0.32)
    readonly property color edge: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    readonly property color panel: Theme.surfaceContainerHigh
    readonly property var rates: [
        { label: tr("Live"), values: report?.live },
        { label: tr("Average"), values: current.observed_ms ? [current.rx * 1000 / current.observed_ms, current.tx * 1000 / current.observed_ms] : null },
        { label: tr("Peak"), values: [current.peak_rx, current.peak_tx] }
    ]
    spacing: Theme.spacingM
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function percent(fraction) { return (fraction * 100).toLocaleString(Qt.locale(), "f", 1) + "%"; }
    function aggregation() {
        if (period === "day") return tr("Hourly");
        if (trend.some(bucket => bucket.date.length === 7)) return tr("Monthly");
        if (trend.some(bucket => /^\d{4}$/.test(bucket.label))) return tr("Yearly");
        return tr("Daily");
    }

    DCard {
        objectName: "networkTrafficSummary"
        width: parent.width
        color: root.panel
        border.color: root.edge
        implicitHeight: summary.implicitHeight + pad * 2

        Column {
            id: summary
            width: parent.width
            spacing: Theme.spacingM

            Row {
                width: parent.width
                spacing: Theme.spacingM
                Repeater {
                    model: [ {icon: "download", value: root.current.rx, delta: root.report?.delta_rx},
                             {icon: "upload", value: root.current.tx, delta: root.report?.delta_tx} ]
                    Column {
                        id: tile
                        required property int index
                        required property var modelData
                        width: (summary.width - summary.spacing) / 2
                        spacing: Theme.spacingS
                        Row {
                            spacing: Theme.spacingS
                            DIcon { name: tile.modelData.icon; size: Theme.iconSizeSmall; color: Theme.surfaceText }
                            StyledText { text: root.names[tile.index]; color: Theme.surfaceText }
                        }
                        StyledText {
                            width: parent.width
                            text: Format.bytes(tile.modelData.value)
                            font.pixelSize: Theme.fontSizeDisplay
                            minimumPixelSize: Theme.fontSizeMedium
                            fontSizeMode: Text.HorizontalFit
                            elide: Text.ElideRight
                            color: Theme.surfaceText
                        }
                        DeltaBadge {
                            width: Math.min(singleLineWidth, parent.width)
                            visible: root.period !== "all"
                            period: root.period
                            delta: tile.modelData.delta
                            changeText: Format.change(delta)
                            missingComparisonText: root.tr("No comparison")
                            increaseColor: Theme.primary
                            decreaseColor: Theme.primary
                        }
                    }
                }
            }
            Rectangle { width: parent.width; height: Theme.outlineWidth; color: root.line }
            RowLayout {
                width: parent.width
                StyledText { Layout.fillWidth: true; text: root.tr("Traffic distribution"); color: root.muted; elide: Text.ElideRight }
                StyledText { text: root.current.rx == null && root.current.tx == null ? "—" : Format.bytes(root.total); color: Theme.surfaceText }
            }
            Rectangle {
                id: distribution
                objectName: "networkTrafficDistribution"
                width: parent.width
                height: 7
                radius: height / 2
                color: root.total > 0 ? root.muted : root.line
                clip: true
                Rectangle { width: parent.width * root.receivedShare; height: parent.height; radius: parent.radius; color: Theme.surfaceText }
                Rectangle {
                    visible: root.receivedShare > 0 && root.receivedShare < 1
                    x: Math.max(0, Math.min(parent.width - width, parent.width * root.receivedShare - width / 2))
                    width: 3; height: parent.height; color: root.panel
                }
            }
            RowLayout {
                width: parent.width
                Repeater {
                    model: root.names
                    StyledText {
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        horizontalAlignment: index ? Text.AlignRight : Text.AlignLeft
                        elide: Text.ElideRight
                        text: "● " + modelData + " · " + (root.total > 0 ? root.percent(index ? 1 - root.receivedShare : root.receivedShare) : "—")
                        color: root.muted
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }
    }

    DCard {
        objectName: "networkTransferSpeed"
        width: parent.width
        color: root.panel
        border.color: root.edge
        implicitHeight: rateBody.implicitHeight + pad * 2
        Column {
            id: rateBody
            width: parent.width
            spacing: Theme.spacingM
            RowLayout {
                width: parent.width
                StyledText { Layout.fillWidth: true; text: root.tr("Transfer speed"); color: Theme.surfaceText }
                DIcon { name: "speed"; size: Theme.iconSizeSmall; color: root.muted }
            }
            Grid {
                id: speeds
                width: parent.width
                columns: width < 300 ? 1 : 3
                spacing: Theme.spacingM
                Repeater {
                    model: root.rates
                    Column {
                        id: rate
                        required property int index
                        required property var modelData
                        width: (speeds.width - (speeds.columns - 1) * speeds.spacing) / speeds.columns
                        spacing: Theme.spacingS
                        Row {
                            spacing: Theme.spacingXS
                            Rectangle {
                                visible: rate.index === 0 && rate.modelData.values != null
                                width: 6; height: width; radius: width / 2
                                color: "#78bc8a"; anchors.verticalCenter: parent.verticalCenter
                            }
                            StyledText { text: rate.modelData.label; color: root.muted }
                        }
                        StyledText { width: parent.width; text: "↓  " + Format.bytes(rate.modelData.values?.[0], true); elide: Text.ElideRight }
                        StyledText { width: parent.width; text: "↑  " + Format.bytes(rate.modelData.values?.[1], true); elide: Text.ElideRight }
                    }
                }
            }
        }
    }

    UsageChart {
        id: chart
        width: parent.width
        title: ""
        inlineTitle: root.tr("Traffic over time")
        footerLabel: root.aggregation()
        footerValue: recordedPoints > 0 ? root.tr("Peak") + " · " + Format.bytes(root.bucketPeak) : ""
        minimumPlotHeight: width >= 430 ? 150 : 104
        strokeColor: Theme.surfaceText
        metric: "network"
        period: root.period
        live: root.live
        scrollHost: root.scrollHost
        drillDown: false
        measurementFormatter: value => Format.bytes(value)
        buckets: root.trend.map(bucket => {
            const value = root.direction ? bucket.tx : bucket.rx;
            return Object.assign({}, bucket, {seconds: value ?? 0, observed_days: value == null ? 0 : 1});
        })
        headerControl: DButtonGroup {
            objectName: "networkChartDirection"
            width: Math.min(Math.max(naturalWidth + 22, 162), 220, chart.width * 0.55)
            maximumWidth: width
            model: root.names
            size: "small"
            checkEnabled: false
            selectedColor: Theme.withAlpha(Theme.surfaceText, 0.17)
            selectedContentColor: Theme.surfaceText
            unselectedColor: "transparent"
            unselectedContentColor: root.muted
            currentIndex: root.direction
            onSelectionChanged: (index, selected) => { if (selected) root.direction = index; }
        }
    }

    RowLayout {
        width: parent.width
        spacing: Theme.spacingS
        DIcon { name: "wifi"; size: Theme.iconSizeSmall; color: Theme.surfaceText }
        StyledText { Layout.maximumWidth: Math.max(80, root.width - 200); text: root.tr("Top networks"); color: Theme.surfaceText; elide: Text.ElideRight; font.weight: Theme.fontWeightMedium }
        Rectangle {
            visible: root.ranked.length > 0 && root.width >= 330
            implicitWidth: Math.max(24, counter.implicitWidth + Theme.spacingS * 2)
            implicitHeight: 24
            radius: height / 2
            color: root.panel
            StyledText { id: counter; anchors.centerIn: parent; text: String(root.ranked.length); color: root.muted; font.pixelSize: Theme.fontSizeSmall }
        }
        Item { Layout.fillWidth: true }
        DDropdown {
            objectName: "networkRankingMetric"
            Accessible.name: root.tr("Rank networks by")
            text: ""
            dropdownWidth: Math.min(140, Math.floor(root.width * 0.43))
            Layout.preferredWidth: dropdownWidth
            options: root.names
            optionValues: ["rx", "tx"]
            currentValue: root.rankMetric
            onValueChanged: value => root.rankMetric = value
        }
    }
    StyledText {
        visible: root.ranked.length === 0
        text: root.tr("No measured Wi-Fi traffic")
        color: root.muted
    }
    Repeater {
        model: root.ranked
        DCard {
            id: rankedCard
            objectName: "networkRankingRow"
            required property int index
            required property var modelData
            readonly property real fraction: root.rankedTotal > 0 ? (modelData[root.rankMetric] ?? 0) / root.rankedTotal : 0
            width: root.width
            color: root.panel
            border.color: root.edge
            clickable: true
            pad: Theme.spacingM
            implicitHeight: rankContent.implicitHeight + pad * 2
            Accessible.role: Accessible.Button
            Accessible.name: "#" + (index + 1) + ", " + modelData.name + ", " + Format.pair(modelData.rx, modelData.tx)
            onClicked: root.historyRequested(modelData.type, modelData.id)
            RowLayout {
                id: rankContent
                width: parent.width
                spacing: Theme.spacingS
                StyledText { visible: rankedCard.width >= 380; text: "#" + (rankedCard.index + 1); color: root.muted; font.pixelSize: Theme.fontSizeSmall }
                Rectangle {
                    Layout.preferredWidth: 34; Layout.preferredHeight: 34
                    radius: Math.min(Theme.cornerRadius, 9); color: Theme.withAlpha(Theme.surfaceText, 0.10)
                    DIcon { anchors.centerIn: parent; name: rankedCard.modelData.icon; size: Theme.iconSizeMedium; color: Theme.surfaceText }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Theme.spacingS
                    StyledText {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: rankedCard.modelData.name
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignLeft
                        color: Theme.surfaceText; elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spacingS
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 4
                            radius: 2; color: root.line
                            Rectangle { width: parent.width * rankedCard.fraction; height: parent.height; radius: 2; color: Theme.surfaceText }
                        }
                        StyledText { text: root.rankedTotal ? root.percent(rankedCard.fraction) : "—"; color: root.muted; font.pixelSize: Theme.fontSizeSmall }
                    }
                }
                Column {
                    spacing: Theme.spacingXS
                    StyledText { id: rankRx; width: parent.width; horizontalAlignment: Text.AlignRight; text: "↓ " + Format.bytes(rankedCard.modelData.rx); color: root.rankMetric === "rx" ? Theme.surfaceText : root.muted; font.pixelSize: Theme.fontSizeSmall }
                    StyledText { id: rankTx; width: parent.width; horizontalAlignment: Text.AlignRight; text: "↑ " + Format.bytes(rankedCard.modelData.tx); color: root.rankMetric === "tx" ? Theme.surfaceText : root.muted; font.pixelSize: Theme.fontSizeSmall }
                    width: Math.max(rankRx.implicitWidth, rankTx.implicitWidth)
                }
            }
        }
    }
}
