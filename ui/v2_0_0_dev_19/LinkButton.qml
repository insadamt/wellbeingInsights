// Quiet way onward from a section heading.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

DButton {
    id: root
    variant: "text"
    buttonHeight: Theme.buttonHeightXXS
    minimumWidth: 0
    horizontalPadding: Theme.spacingS
    textColor: Theme.withAlpha(Theme.surfaceText, hovered || visualFocus ? 1 : Ink.secondary)
}
