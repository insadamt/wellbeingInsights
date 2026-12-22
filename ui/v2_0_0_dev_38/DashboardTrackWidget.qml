// Key presses, clicks, network data or AI tokens of today as a dashboard tile with its hours. Reads the report the
// dashboard already asks for its tracks, so any number of these tiles costs one request.
import QtQuick
import qs.Common
import "Tracks.js" as Tracks

DashboardTile {
    id: root
    objectName: "wellbeingTrackWidget_" + source
    property string source: "keyboard"
    property var report: null
    readonly property var kind: Tracks.find(source)
    readonly property var track: report?.tracks.find(item => item.id === source) ?? null
    readonly property bool known: track !== null && track.total !== null
    label: I18n.trFor("wellbeingInsights", kind.label)
    page: kind.page
    value: Tracks.total(kind, track?.total)
    number: known ? track.total : 0
    delta: track?.delta ?? null
    basis: track?.basis ?? null
    previous: track?.previous != null ? kind.format(track.previous) : ""
    bars: track?.values ?? []
    ghost: track?.ghost ?? []
    current: report?.now_hour ?? -1
}
