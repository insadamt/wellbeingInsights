// Quiet way onward from a section heading. Its text, not its hover shape, ends where the columns below it end.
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
    transform: Translate { x: I18n.isRtl ? -Theme.spacingS : Theme.spacingS }
    textColor: Theme.withAlpha(Theme.surfaceText, hovered || visualFocus ? 1 : Ink.secondary)
}
