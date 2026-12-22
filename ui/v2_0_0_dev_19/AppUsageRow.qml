// Breakdown row: identity and result on one line, the share bar spanning beneath; the change stays quiet beside the value.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.Services
import qs.DCommon.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    property var app: ({id: "", seconds: 0, share: 0, delta: null})
    property int rank: 0
    property string metric: "screen_time"
    property var comparison: null
    property string period: "day"
    property bool omitComparison: false
    readonly property string appName: app.name ?? WellbeingService.appName(app.id)
    readonly property string formattedValue: Format.measurement(app.observed === false ? null : app.seconds, metric)
    readonly property real shareRatio: Math.min(1, Math.max(0, (app.share ?? 0) / 100))
    readonly property string shareText: app.observed === false ? "—" : (app.share ?? 0).toLocaleString(Qt.locale(), "f", 1) + "%"
    signal inspectRequested(string appId)
    onClicked: inspectRequested(app.canonical_id ?? app.id)
    Accessible.name: appName + ", " + formattedValue + ", " + shareText
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
        + (omitComparison || app.delta?.seconds == null ? "" : ". " + Format.delta(app.delta, metric))
    height: body.implicitHeight + Theme.spacingS * 2 + Theme.spacingXS * 2
    surfaceColor: Theme.withAlpha(Theme.surfaceText, 0.055)

    readonly property bool engaged: enabled && (isHovered || activeFocus)
    readonly property bool animateFeedback: visible && !DCommon.Style.reduceMotion

    component ChangePill: DeltaBadge {
        plain: true
        metric: root.metric
        delta: root.app.delta
        comparison: root.comparison
        period: root.period
        visible: !root.omitComparison && root.app.delta?.seconds != null
    }

    Row {
        id: body
        x: Theme.spacingM
        width: parent.width - Theme.spacingM * 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingM
        layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
        ArchivedAppIcon {
            app: root.app
            iconSize: Theme.iconSizeLarge
            anchors.verticalCenter: parent.verticalCenter
        }
        Column {
            width: Math.max(0, body.width - Theme.iconSizeLarge - chevron.width - body.spacing * 2)
            spacing: Theme.spacingXS
            anchors.verticalCenter: parent.verticalCenter
            Item {
                width: parent.width
                height: Math.max(nameText.implicitHeight, result.implicitHeight)
                StyledText {
                    id: nameText
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - result.width - Theme.spacingM)
                    text: root.appName
                    color: root.contentColor
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                Row {
                    id: result
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.spacingS
                    layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
                    ChangePill { anchors.verticalCenter: parent.verticalCenter; width: Math.min(singleLineWidth, root.width * 0.3) }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.formattedValue
                        color: root.contentColor
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: Theme.fontSizeMedium + 1
                    }
                }
            }
            Item {
                width: parent.width
                height: shareLabel.implicitHeight
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - shareLabel.width - Theme.spacingS)
                    height: Math.max(5, Theme.outlineWidth * 4)
                    radius: height / 2
                    color: Theme.withAlpha(Theme.outline, 0.24)
                    Rectangle {
                        anchors.right: I18n.isRtl ? parent.right : undefined
                        width: parent.width * root.shareRatio
                        height: parent.height
                        radius: parent.radius
                        color: Theme.primary
                    }
                }
                StyledText {
                    id: shareLabel
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.fontSizeMedium * 3.2
                    horizontalAlignment: I18n.isRtl ? Qt.AlignLeft : Qt.AlignRight
                    text: root.shareText
                    color: root.supportingContentColor
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
        DIcon {
            id: chevron
            anchors.verticalCenter: parent.verticalCenter
            name: I18n.isRtl ? "chevron_left" : "chevron_right"
            size: Theme.iconSizeSmall
            color: root.engaged ? root.contentColor : root.supportingContentColor
            transform: Translate {
                x: root.engaged ? (I18n.isRtl ? -1 : 1) * Theme.spacingXS : 0
                Behavior on x {
                    enabled: root.animateFeedback
                    NumberAnimation { duration: Theme.shortDuration; easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
