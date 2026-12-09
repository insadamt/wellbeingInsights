// Presents one unregistered hardware detection using a native card and Add action.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

DCard {
    id: root
    required property var detection
    property bool busy: false
    signal addRequested()
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, 0.28)
    implicitHeight: content.implicitHeight + 2 * pad

    RowLayout {
        id: content
        width: parent.width
        spacing: Theme.spacingS
        DIcon { name: Labels.icon(root.detection.kind); size: Theme.iconSizeMedium }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingXS
            StyledText {
                Layout.fillWidth: true
                text: root.detection.name
                textFormat: Text.PlainText
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.Wrap
            }
            StyledText {
                Layout.fillWidth: true
                text: I18n.trFor("wellbeingInsights", Labels.transport(root.detection.transport))
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                wrapMode: Text.Wrap
            }
        }
        DButton {
            objectName: "digitalActivityAddDetection"
            text: I18n.trFor("wellbeingInsights", "Add")
            Accessible.name: I18n.trFor("wellbeingInsights", "Add %1").arg(root.detection.name)
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy
            onClicked: root.addRequested()
        }
    }
}
