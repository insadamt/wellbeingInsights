// Key presses, clicks, network data or AI tokens of today as a dashboard tile with its hours. Reads the report the
// dashboard already asks for its tracks, so any number of these tiles costs one request.
import QtQuick
import qs.Common
import "AiFormat.js" as Ai
import "NetworkFormatDecimal.js" as Bytes

DashboardTile {
    id: root
    objectName: "wellbeingTrackWidget_" + source
    property string source: "keyboard"
    property var report: null
    readonly property var kinds: ({keyboard: ["Key presses", "keyboard", value => Ai.count(value)], pointing: ["Clicks", "pointing", value => Ai.count(value)],
        network: ["Data", "networkOverview", value => Bytes.bytes(value)], ai: ["AI tokens", "aiOverview", value => Ai.tokens(value)]})
    readonly property var format: kinds[source][2]
    readonly property var track: report?.tracks.find(item => item.id === source) ?? null
    readonly property bool known: track !== null && track.total !== null
    label: I18n.trFor("wellbeingInsights", kinds[source][0])
    page: kinds[source][1]
    value: known ? format(track.total) : "—"
    number: known ? track.total : 0
    delta: track?.delta ?? null
    basis: track?.basis ?? null
    previous: track?.previous != null ? format(track.previous) : ""
    bars: track?.values ?? []
    ghost: track?.ghost ?? []
    current: report?.now_hour ?? -1
}
