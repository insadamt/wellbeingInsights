// Shared appearing and disappearing; instant when the user prefers reduced motion. Popups need the zero duration,
// because they run their transitions even when those are disabled.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon

NumberAnimation {
    property bool quick: false
    property: "opacity"
    duration: DCommon.Style.reduceMotion ? 0 : quick ? Theme.shorterDuration : Theme.shortDuration
}
