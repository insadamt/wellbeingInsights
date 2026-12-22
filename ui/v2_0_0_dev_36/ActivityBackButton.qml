// Consistent, keyboard-focusable back action for nested Digital Activity pages.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DActionButton {
    id: root
    required property string destinationLabel
    objectName: "digitalActivityBack"
    iconName: I18n.isRtl ? "arrow_forward" : "arrow_back"
    tooltipText: destinationLabel
    Accessible.name: destinationLabel
}
