// Shared deceleration for anything that moves or resizes; instant when the user prefers reduced motion.
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon

NumberAnimation {
    property bool quick: false
    duration: DCommon.Style.reduceMotion ? 0 : quick ? Theme.shortDuration : Theme.mediumDuration
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Theme.expressiveCurves.emphasizedDecel
}
