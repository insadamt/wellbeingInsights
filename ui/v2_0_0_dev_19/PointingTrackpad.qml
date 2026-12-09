// Illustrated laptop deck and button split. The zones select totals, not contact positions.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root
    objectName: "digitalActivityTrackpadIllustration"
    implicitWidth: 560
    implicitHeight: Math.round(width * 0.62)
    property string clickCount: ""
    property string leftCount: ""
    property string rightCount: ""
    property string selected: "272"
    property string shareText: ""
    property string selectionLabel: ""
    signal buttonSelected(string code)
    Accessible.name: I18n.trFor("wellbeingInsights", "Trackpad")

    Rectangle {
        id: deck
        anchors.fill: parent
        anchors.margins: Theme.spacingXS
        radius: Math.min(24, width * 0.07)
        color: Theme.withAlpha(Theme.surfaceText, 0.045)
        border.width: 1
        border.color: Theme.withAlpha(Theme.surfaceText, 0.22)

        Row {
            id: keys
            width: parent.width * 0.88
            height: deck.height * 0.07
            anchors.top: parent.top
            anchors.topMargin: deck.height * 0.05
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: width * 0.013
            Repeater {
                model: 11
                Rectangle {
                    width: (keys.width - 10 * keys.spacing) / 11
                    height: keys.height
                    radius: height * 0.22
                    color: Theme.withAlpha(Theme.surfaceText, 0.11)
                }
            }
        }

        Rectangle {
            width: parent.width * 0.63
            height: keys.height
            anchors.top: keys.bottom
            anchors.topMargin: deck.height * 0.019
            anchors.horizontalCenter: parent.horizontalCenter
            radius: height * 0.22
            color: Theme.withAlpha(Theme.surfaceText, 0.11)
        }

        Rectangle {
            id: frame
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: parent.height * 0.085
            width: parent.width * 0.69
            height: parent.height * 0.68
            radius: Math.min(17, width * 0.055)
            color: Theme.surface
            border.width: 1
            border.color: Theme.withAlpha(Theme.surfaceText, 0.28)

            Rectangle {
                id: pad
                anchors.fill: parent
                anchors.margins: 3
                radius: Math.max(0, frame.radius - 3)
                color: Theme.withAlpha(Theme.surfaceText, 0.075)
                border.width: 1
                border.color: Theme.withAlpha(Theme.surfaceText, 0.10)

                Column {
                    width: parent.width - 8
                    y: Math.max(2, (split.y - implicitHeight) / 2)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.spacingXS
                    StyledText {
                        objectName: "digitalActivityTrackpadSelectedShare"
                        width: parent.width
                        text: root.shareText
                        color: Theme.surfaceText
                        font.pixelSize: Math.max(16, Math.min(46, pad.width * 0.14))
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                    StyledText {
                        width: parent.width
                        text: root.selectionLabel
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                }

                Row {
                    id: split
                    width: parent.width - 2
                    height: parent.height * 0.29
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2
                    Repeater {
                        model: [{code: "272", label: I18n.trFor("wellbeingInsights", "Left click"), count: root.leftCount},
                                {code: "273", label: I18n.trFor("wellbeingInsights", "Right click"), count: root.rightCount}]
                        Rectangle {
                            id: zone
                            required property var modelData
                            required property int index
                            readonly property bool selected: root.selected === modelData.code
                            width: (split.width - split.spacing) / 2
                            height: split.height
                            bottomLeftRadius: index === 0 ? pad.radius : 0
                            bottomRightRadius: index === 1 ? pad.radius : 0
                            color: selected ? Theme.withAlpha(Theme.surfaceText, 0.87) : Theme.withAlpha(Theme.surfaceText, 0.12)
                            DButton {
                                anchors.fill: parent
                                minimumWidth: 0
                                maximumWidth: width
                                buttonHeight: Math.round(height)
                                variant: "text"
                                text: zone.modelData.count
                                textColor: zone.selected ? Theme.surface : Theme.surfaceText
                                Accessible.name: zone.modelData.label + ": " + text
                                Accessible.checkable: true
                                Accessible.checked: zone.selected
                                onClicked: root.buttonSelected(zone.modelData.code)
                            }
                        }
                    }
                }
            }
        }
    }
}
