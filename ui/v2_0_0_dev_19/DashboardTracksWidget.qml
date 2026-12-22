// Today across every source, on one time axis: the overview page's board inside a dashboard card.
import QtQuick
import qs.Common
import qs.Modules.DDash.Overview

Card {
    id: root
    objectName: "wellbeingTracksWidget"
    property var controller: null
    property var report: null
    clipContent: true
    Accessible.name: I18n.trFor("wellbeingInsights", "Today by the hour")
    TrackBoard {
        // The row's hover area reaches past its text, so the board keeps that much room inside the card.
        x: Theme.spacingM
        width: parent.width - Theme.spacingM * 2
        height: parent.height
        report: root.report
        liveToday: root.controller?.todaySnapshot ?? null
        today: root.controller?.currentDate ?? ""
        firstDay: root.controller?.firstDayOfWeek ?? 1
        selection: ({kind: "day", anchor: root.controller?.currentDate ?? ""})
        narrow: width < Theme.fontSizeMedium * 40
        barsX: narrow ? width * 0.4 : Math.round(Theme.fontSizeMedium * 25)
        rowHeight: Math.max(Theme.fontSizeMedium * 2.6, (height - head - Theme.spacingS - Theme.fontSizeSmall - 2) / sources.length)
        onPageRequested: page => root.controller?.openWindow("", page)
    }
}
