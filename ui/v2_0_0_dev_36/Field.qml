// Text field of every form: outlined, with its label in the border and its help or problem underneath.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

DTextField {
    outlined: true
    width: parent?.width ?? implicitWidth
    controlHeight: Theme.buttonHeightS + 6
    normalBorderColor: Theme.withAlpha(Theme.surfaceText, 0.34)
    placeholderColor: Theme.withAlpha(Theme.surfaceText, Ink.tertiary)
}
