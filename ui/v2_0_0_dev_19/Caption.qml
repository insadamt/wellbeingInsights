// Secondary text: labels, units and notes. Always derived from the main ink, never from the theme's variant colour.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

StyledText {
    color: Theme.withAlpha(Theme.surfaceText, Ink.secondary)
    font.pixelSize: Theme.fontSizeSmall
    wrapMode: Text.NoWrap
    maximumLineCount: 1
    // Stated so that a box wider than its text mirrors in right-to-left languages.
    horizontalAlignment: Text.AlignLeft
}
