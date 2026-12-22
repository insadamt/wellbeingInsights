// Every source of a period on one time axis, with the period before drawn behind it. Moving along the bars reads all
// sources at that moment. Shared by the overview page and the dashboard; today's screen time comes from the live
// snapshot, because the archive only stores it every few minutes. Depends on an overview_query report.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "Buckets.js" as Buckets
import "Comparison.js" as Comparison
import "Ink.js" as Ink
import "Mirror.js" as Mirror
import "NetworkFormatDecimal.js" as Bytes
import "Presentation.js" as Dates

Item {
    id: board
    objectName: "digitalActivityTracks"
    property var report: null
    property var liveToday: null
    property var selection: ({kind: "day", anchor: ""})
    property string today: ""
    property int firstDay: 1
    property bool narrow: false
    property real barsX: width * 0.42
    property real rowHeight: Theme.fontSizeMedium * 4.3
    // Rows of one unit are drawn to one scale, so their heights compare; different units each keep their own.
    property bool sharesScale: false
    readonly property real highest: sharesScale ? Math.max(0, ...(report?.tracks ?? []).map(track => Math.max(0, ...track.values.map(value => value ?? 0), ...track.ghost.slice(0, track.values.length).map(value => value ?? 0)))) : 0
    property var scrollHost: null
    readonly property string period: report?.period ?? selection.kind
    readonly property int current: Buckets.currentIndex(report?.labels ?? [], today, report?.now_hour ?? null)
    readonly property string ghostName: Comparison.ghostName(text => board.tr(text), selection, today, firstDay)
    readonly property bool hasGhost: (report?.tracks ?? []).some(track => track.ghost.some(value => value > 0))
    readonly property real head: Theme.fontSizeSmall + Theme.spacingS
    // Left edge of the bars; they swap sides with the figures in right-to-left languages.
    readonly property real plotX: I18n.isRtl ? 0 : barsX
    readonly property int marked: pointer.containsMouse ? ruler.indexAt(pointer.mouseX) : -1
    // {id, label, icon? | logo?, page, format}; a click on a row asks for its page.
    property var sources: [
        {id: "screen", label: tr("Screen time"), icon: "schedule", page: "insights", format: value => Dates.compactDuration(value)},
        {id: "keyboard", label: tr("Key presses"), icon: "keyboard", page: "keyboard", format: value => Ai.count(value)},
        {id: "pointing", label: tr("Clicks"), icon: "mouse", page: "pointing", format: value => Ai.count(value)},
        {id: "network", label: tr("Data"), icon: "swap_vert", page: "networkOverview", format: value => Bytes.bytes(value)},
        {id: "ai", label: tr("AI tokens"), icon: "token", page: "aiOverview", format: value => Ai.tokens(value)}
    ]
    signal pageRequested(string page)
    signal selectionRequested(var selection)
    implicitHeight: head + rowHeight * sources.length + Theme.spacingS + Theme.fontSizeSmall + 2
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function trackOf(id) {
        const track = report?.tracks.find(item => item.id === id) ?? ({id: id, total: null, previous: null, delta: null, values: [], ghost: []});
        if (id !== "screen" || !liveToday) return track;
        // The live total brings its own comparison; the report's may be with another stretch of yesterday.
        return Object.assign({}, track, {basis: liveToday.comparison_basis ?? track.basis, total: liveToday.current.total, previous: liveToday.comparison.available ? liveToday.previous?.total ?? null : null, delta: liveToday.total_delta});
    }

    Row {
        x: Mirror.place(I18n.isRtl, board.width, board.barsX, width)
        spacing: Theme.spacingM
        visible: board.hasGhost && board.marked < 0
        Repeater {
            model: [Comparison.shownName(text => board.tr(text), board.selection, board.today, board.firstDay), board.ghostName]
            Row {
                required property string modelData
                required property int index
                spacing: Theme.spacingXS + 1
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 2; color: Theme.withAlpha(Theme.surfaceText, index ? 0.06 : 0.88); border.width: index; border.color: Theme.withAlpha(Theme.surfaceText, 0.5) }
                Caption { text: modelData }
            }
        }
    }
    Caption {
        x: Mirror.place(I18n.isRtl, board.width, board.barsX, width)
        visible: board.marked >= 0
        text: board.marked >= 0 ? Buckets.title(board.report?.labels[board.marked], Qt.locale()) : ""
        color: Theme.surfaceText
        font.weight: Theme.fontWeightMedium
    }
    Rectangle {
        visible: board.marked >= 0
        x: board.plotX + ruler.centerOf(board.marked) - width / 2
        y: board.head
        width: Math.max(3, ruler.slot)
        height: board.rowHeight * board.sources.length
        radius: 4
        color: Theme.withAlpha(Theme.surfaceText, Ink.raised)
    }
    Column {
        id: rows
        y: board.head
        width: parent.width
        Repeater {
            model: board.sources
            OverviewTrack {
                id: line
                required property var modelData
                required property int index
                objectName: "digitalActivityTrack_" + modelData.id
                width: rows.width
                height: board.rowHeight
                text: modelData.label
                iconName: modelData.icon ?? ""
                logo: modelData.logo ?? ""
                formatValue: modelData.format
                track: board.trackOf(modelData.id)
                period: board.period
                marked: board.marked
                current: board.current
                ghostName: board.ghostName
                highest: board.highest
                barsX: board.barsX
                narrow: board.narrow
                onClicked: board.pageRequested(modelData.page)
                Rectangle {
                    visible: line.index < board.sources.length - 1
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: Theme.outlineWidth
                    color: Theme.withAlpha(Theme.surfaceText, Ink.line)
                }
            }
        }
    }
    Bars { id: ruler; visible: false; animated: false; width: board.width - board.barsX; values: board.report?.labels ?? [] }
    Rectangle { x: board.plotX; y: board.head + board.rowHeight * board.sources.length; width: ruler.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.strongLine) }
    Repeater {
        model: Buckets.ticks(board.report?.labels ?? [], Math.floor(ruler.width / (Theme.fontSizeSmall * (ruler.count <= 7 ? 3.6 : 2.8))))
        Caption {
            required property int modelData
            x: Math.max(0, Math.min(board.width - width, board.plotX + ruler.centerOf(modelData) - width / 2))
            y: board.head + board.rowHeight * board.sources.length + Theme.spacingS
            text: Buckets.axisLabel(board.report?.labels[modelData] ?? "", ruler.count, Qt.locale())
            color: Theme.withAlpha(Theme.surfaceText, modelData === board.current || modelData === board.marked ? 1 : Ink.secondary)
        }
    }
    MouseArea {
        id: pointer
        objectName: "digitalActivityScrubber"
        x: board.plotX
        y: board.head
        width: ruler.width
        height: board.rowHeight * board.sources.length
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // Days and months open in place; an hour has nothing finer, so it opens the source it belongs to.
        onClicked: mouse => {
            const next = board.marked >= 0 ? Buckets.target(board.report.labels[board.marked]) : null;
            if (next && Dates.validSelection(next, board.today)) board.selectionRequested(next);
            else if (!next) board.pageRequested(board.sources[Math.min(board.sources.length - 1, Math.floor(mouse.y / board.rowHeight))].page);
        }
        onWheel: wheel => { if (wheel.phase === Qt.ScrollEnd) board.scrollHost?.forwardWheelEnd(); else board.scrollHost?.forwardWheel(wheel); }
    }
}
