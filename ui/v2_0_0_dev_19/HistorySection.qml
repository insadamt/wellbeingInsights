// History of a page: the chart with its legend and metric, and beside it the last seven periods.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Buckets.js" as Buckets
import "Comparison.js" as Comparison
import "Ink.js" as Ink
import "Mirror.js" as Mirror

Column {
    id: root
    property string title: ""
    property string note: ""
    // Selection the report answers; drives names, not data.
    property var selection: ({kind: "day", anchor: ""})
    property string today: ""
    property int firstDay: 1
    property bool live: true
    property var scrollHost: null
    // ===== Chart =====
    property var keys: []
    property var values: []
    property var ghost: []
    property bool time: false
    property real minimumPeak: 0
    property var formatValue: value => String(value)
    property var formatTick: formatValue
    property int nowHour: new Date().getHours()
    // Bucket kept bright while the chart shows more than the selected period.
    property int selected: -1
    // Charts of days or months open them; an hourly chart has nothing finer.
    property bool opensAny: selection.kind !== "day"
    // ===== Trend =====
    property var trend: []
    property bool inProgress: Buckets.currentIndex(keys, today, nowHour) >= 0 && selection.kind !== "all" && Comparison.distance(selection, today, firstDay) === 0
    property alias controls: heading.controls
    readonly property bool wide: width >= Theme.fontSizeMedium * 46
    readonly property bool showsTrend: trendChart.useful
    // An earlier period that draws nothing gets no entry in the legend.
    readonly property bool hasGhost: ghost.some(value => value > 0)
    readonly property string ghostName: hasGhost ? Comparison.ghostName(tr, selection, today, firstDay) : ""
    signal opened(var selection)
    spacing: Theme.spacingM
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    component Swatch: Row {
        id: swatch
        property string label: ""
        property bool hollow: false
        spacing: Theme.spacingXS + 1
        height: Theme.buttonHeightXS
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 9; height: 9; radius: 2
            color: Theme.withAlpha(Theme.surfaceText, swatch.hollow ? 0.06 : 0.88)
            border.width: swatch.hollow ? 1 : 0
            border.color: Theme.withAlpha(Theme.surfaceText, 0.5)
        }
        Caption { anchors.verticalCenter: parent.verticalCenter; text: swatch.label }
    }

    SectionTitle {
        id: heading
        width: parent.width
        title: root.title
        note: root.note
    }
    Item {
        width: parent.width
        height: root.wide || !root.showsTrend ? Math.max(chart.y + chart.height, trendChart.visible ? trendChart.height : 0) : chart.y + chart.height + Theme.spacingL + trendChart.height
        Row {
            id: legend
            visible: root.hasGhost
            x: Mirror.place(I18n.isRtl, parent.width, chart.gutter, width)
            spacing: Theme.spacingM
            height: visible ? Theme.fontSizeSmall + Theme.spacingXS : 0
            Swatch { height: parent.height; label: Comparison.shownName(text => root.tr(text), root.selection, root.today, root.firstDay) }
            Swatch { height: parent.height; label: root.ghostName; hollow: true }
        }
        BarChart {
            id: chart
            objectName: "wellbeingUsageChart"
            x: Mirror.place(I18n.isRtl, parent.width, 0, width)
            y: legend.visible ? legend.height + Theme.spacingM : Theme.spacingXS
            width: root.wide && root.showsTrend ? parent.width - trendChart.width - Theme.spacingXL * 2 : parent.width
            height: implicitHeight
            keys: root.keys
            values: root.values
            ghost: root.ghost
            ghostLabel: root.ghostName
            time: root.time
            minimumPeak: root.minimumPeak
            formatValue: root.formatValue
            formatTick: root.formatTick
            current: root.inProgress ? Buckets.currentIndex(root.keys, root.today, root.nowHour) : -1
            selected: root.selected
            opens: root.opensAny
            scrollHost: root.scrollHost
            onActivated: index => root.opened(Buckets.target(root.keys[index]))
        }
        Rectangle {
            visible: root.wide && root.showsTrend
            x: Mirror.place(I18n.isRtl, parent.width, chart.width + Theme.spacingXL, width)
            width: Theme.outlineWidth
            height: parent.height
            color: Theme.withAlpha(Theme.surfaceText, Ink.line)
        }
        PeriodTrend {
            id: trendChart
            visible: useful
            x: Mirror.place(I18n.isRtl, parent.width, root.wide ? parent.width - width : 0, width)
            y: root.wide ? 0 : chart.y + chart.height + Theme.spacingL
            width: root.wide ? implicitWidth : parent.width
            height: implicitHeight
            plotHeight: root.wide ? chart.y + chart.plotHeight - y - Theme.fontSizeSmall - Theme.spacingS - 3 : Theme.fontSizeMedium * 5
            entries: root.trend
            period: root.selection.kind
            inProgress: root.inProgress
            formatValue: root.formatValue
            onOpened: next => root.opened(next)
        }
    }
}
