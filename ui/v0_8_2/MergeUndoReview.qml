// Reviews the current group and exact identities restored by undo; depends on catalog undo_preview and DMS cards.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DFlickable {
    id: root
    objectName: "wellbeingUnmergeReview"
    property var preview: null
    contentWidth: width
    contentHeight: content.implicitHeight
    clip: true
    Column {
        id: content
        width: parent.width
        spacing: Theme.spacingM
        ArchiveSection {
            width: parent.width
            title: I18n.trFor("wellbeingInsights", "Latest group")
            Row {
                width: parent.width
                spacing: Theme.spacingM
                ArchivedAppIcon { app: root.preview?.group ?? ({}); iconSize: Theme.iconSizeLarge }
                StyledText { width: Math.max(0, parent.width - Theme.iconSizeLarge - parent.spacing); anchors.verticalCenter: parent.verticalCenter; text: root.preview?.group.name ?? "—"; font.weight: Theme.fontWeightMedium; wrapMode: Text.WordWrap }
            }
            StyledText { width: parent.width; text: root.preview?.group.source_ids.join(" · ") ?? ""; color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WrapAnywhere }
        }
        StyledText { text: I18n.trFor("wellbeingInsights", "Separate into"); font.weight: Theme.fontWeightMedium; visible: !!root.preview }
        Repeater {
            model: root.preview?.restored_apps ?? []
            ArchiveSection {
                id: restoredGroup
                required property var modelData
                width: content.width
                Row {
                    width: parent.width
                    spacing: Theme.spacingM
                    ArchivedAppIcon { app: restoredGroup.modelData; iconSize: Theme.iconSizeLarge }
                    Column {
                        width: Math.max(0, parent.width - Theme.iconSizeLarge - parent.spacing)
                        spacing: Theme.spacingXS
                        StyledText { width: parent.width; text: restoredGroup.modelData.name; font.weight: Theme.fontWeightMedium; wrapMode: Text.WordWrap }
                        StyledText { width: parent.width; text: restoredGroup.modelData.source_ids.join("\n"); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WrapAnywhere }
                    }
                }
            }
        }
        StyledText { width: parent.width; text: root.preview ? I18n.trFor("wellbeingInsights", "Undo merges newest first.") : I18n.trFor("wellbeingInsights", "No groups to unmerge"); color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
    }
}
