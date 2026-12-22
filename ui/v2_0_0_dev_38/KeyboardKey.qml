// One keycap of the heatmap. Its brightness settles to the new period; reading it is the board's job.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Tone.js" as Tone

Rectangle {
    id: root
    property string legend: ""
    property var count: null
    property real peak: 1
    property bool marked: false
    readonly property real intensity: Math.min(1, Math.sqrt((count ?? 0) / Math.max(1, peak)))
    radius: Math.min(Theme.cornerRadius / 3, height / 4)
    color: Qt.tint(Theme.surface, Theme.withAlpha(Theme.surfaceText, 0.05 + intensity * 0.85))
    border.width: marked ? 2 : 0
    border.color: Theme.primary
    Behavior on color { enabled: root.visible && !DCommon.Style.reduceMotion; ColorAnimation { duration: Theme.mediumDuration } }
    StyledText {
        anchors.fill: parent
        anchors.margins: Math.min(3, root.width * 0.06)
        // On a small drawing a legend that does not fit says less than none; pointing at the key still names it.
        opacity: truncated ? 0 : 1
        text: root.legend
        font.pixelSize: Math.max(9, Math.min(Theme.fontSizeSmall, root.height * 0.42))
        font.weight: Theme.fontWeightMedium
        horizontalAlignment: Text.AlignHCenter
        minimumPixelSize: 7
        fontSizeMode: Text.HorizontalFit
        wrapMode: Text.NoWrap
        color: root.intensity < 0.3 ? Theme.withAlpha(Theme.surfaceText, root.count ? 0.95 : 0.5) : Tone.over(root.color)
    }
}
