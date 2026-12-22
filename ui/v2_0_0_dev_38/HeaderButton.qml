// The action of a page in the window header. Where the header is short of room it keeps only its icon, so the name of
// the page stays whole; the label then shows as a tooltip and is still read out.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DButton {
    property string label: ""
    property string explanation: ""
    // Set by the header.
    property bool terse: false
    variant: "text"
    textColor: Theme.surfaceText
    buttonHeight: Theme.buttonHeightXS
    minimumWidth: 0
    iconSize: Theme.iconSizeSmall + 2
    text: terse ? "" : label
    tooltipText: terse ? label : explanation || null
}
