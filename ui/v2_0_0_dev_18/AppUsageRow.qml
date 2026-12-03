// App cards group identity and share separately from results; no shared table columns.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import "Presentation.js" as Format
import "UsageListLayout.js" as UsageLayout

DListItem {
    id: root
    property var app: ({id: "", seconds: 0, share: 0, delta: null})
    property int rank: 0
    property string metric: "screen_time"
    property var comparison: null
    property string period: "day"
    property bool omitComparison: false
    readonly property var layout: UsageLayout.cardDimensions(width, Theme.fontSizeMedium, Theme.spacingM, Theme.spacingS)
    readonly property string appName: app.name ?? WellbeingService.appName(app.id)
    readonly property string formattedValue: Format.measurement(app.observed === false ? null : app.seconds, metric)
    readonly property real shareRatio: Math.min(1, Math.max(0, (app.share ?? 0) / 100))
    readonly property string shareText: app.observed === false ? "—" : (app.share ?? 0).toLocaleString(Qt.locale(), "f", 1) + "%"
    signal inspectRequested(string appId)
    onClicked: inspectRequested(app.canonical_id ?? app.id)
    Accessible.name: appName + ", " + formattedValue + ", " + shareText
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
        + (omitComparison || app.delta?.seconds == null ? "" : ". " + Format.delta(app.delta, metric))
    height: (layout.stacked ? stacked.implicitHeight : cardRow.implicitHeight) + Theme.spacingM * 2
    surfaceColor: Theme.withAlpha(Theme.surfaceText, 0.055)

    component ChangePill: DeltaBadge {
        metric: root.metric
        delta: root.app.delta
        comparison: root.comparison
        period: root.period
        visible: !root.omitComparison
    }

    component ShareBar: Rectangle {
        height: Math.max(3, Theme.outlineWidth * 3)
        radius: height / 2
        color: Theme.withAlpha(Theme.outline, 0.24)
        Rectangle {
            width: parent.width * root.shareRatio
            height: parent.height
            radius: parent.radius
            color: Theme.primary
        }
    }

    component Identity: Row {
        layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
        spacing: Theme.spacingS
        StyledText {
            id: identityRank
            visible: root.rank > 0
            width: Math.max(Theme.fontSizeMedium * 2, implicitWidth)
            text: "#" + root.rank
            color: root.supportingContentColor
            font.pixelSize: Theme.fontSizeSmall
            anchors.verticalCenter: parent.verticalCenter
        }
        ArchivedAppIcon {
            app: root.app
            iconSize: Theme.iconSizeLarge
            anchors.verticalCenter: parent.verticalCenter
        }
        StyledText {
            width: Math.max(0, parent.width - Theme.iconSizeLarge
                - (identityRank.visible ? identityRank.width + parent.spacing : 0) - parent.spacing)
            text: root.appName
            color: root.contentColor
            font.weight: Theme.fontWeightMedium
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    component UsageChevron: DIcon {
        name: I18n.isRtl ? "chevron_left" : "chevron_right"
        size: Theme.iconSizeSmall
        color: root.supportingContentColor
    }
    component ShareLabel: StyledText {
        text: root.shareText
        color: root.supportingContentColor
        font.pixelSize: Theme.fontSizeSmall
        elide: Text.ElideRight
    }

    Row {
        id: cardRow
        x: Theme.spacingM
        visible: !root.layout.stacked
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
        Identity { width: root.layout.identity; anchors.verticalCenter: parent.verticalCenter }
        Column {
            width: root.layout.share
            spacing: Theme.spacingXS
            anchors.verticalCenter: parent.verticalCenter
            ShareLabel {
                width: parent.width
                text: root.app.observed === false ? "—" : I18n.trFor("wellbeingInsights", "%1 of usage").arg(root.shareText)
            }
            ShareBar { width: parent.width }
        }
        Column {
            width: root.layout.results
            spacing: Theme.spacingXS
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                width: parent.width
                text: root.formattedValue
                horizontalAlignment: I18n.isRtl ? Qt.AlignLeft : Qt.AlignRight
                font.weight: Theme.fontWeightMedium
                color: root.contentColor
                elide: Text.ElideRight
            }
            ChangePill {
                anchors.right: I18n.isRtl ? undefined : parent.right
                anchors.left: I18n.isRtl ? parent.left : undefined
                width: Math.min(singleLineWidth, parent.width)
            }
        }
        UsageChevron { width: root.layout.chevron; anchors.verticalCenter: parent.verticalCenter }
    }

    Column {
        id: stacked
        x: Theme.spacingM
        width: root.layout.inner
        spacing: Theme.spacingS
        visible: root.layout.stacked
        anchors.verticalCenter: parent.verticalCenter
        Row {
            width: parent.width
            spacing: Theme.spacingS
            layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
            Identity { width: Math.max(0, parent.width - root.layout.chevron - parent.spacing) }
            UsageChevron { width: root.layout.chevron; anchors.verticalCenter: parent.verticalCenter }
        }
        Item {
            width: parent.width
            height: Math.max(compactStats.implicitHeight, compactShare.implicitHeight)
            Row {
                id: compactStats
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - compactShare.width - Theme.spacingS)
                spacing: Theme.spacingS
                layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
                StyledText {
                    id: compactValue
                    width: Math.min(implicitWidth, parent.width * (compactDelta.visible ? 0.48 : 1))
                    text: root.formattedValue
                    color: root.contentColor
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                    anchors.verticalCenter: parent.verticalCenter
                }
                ChangePill {
                    id: compactDelta
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, Math.min(singleLineWidth, parent.width - compactValue.width - parent.spacing))
                }
            }
            ShareLabel {
                id: compactShare
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width * 0.24)
                horizontalAlignment: I18n.isRtl ? Qt.AlignLeft : Qt.AlignRight
            }
        }
        ShareBar { width: parent.width }
    }
}
