// Edits one merged group and separates individual apps; depends on DMS controls and archived icons.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DFlickable {
    id: root
    objectName: "wellbeingGroupEditor"
    property var group: null
    property bool busy: false
    property string chosenIcon: ""
    property string iconPath: ""
    signal saveRequested(string name, string iconHash, string iconPath)
    signal removeRequested(var member)
    function reset() {
        groupName.text = group?.app.name ?? "";
        chosenIcon = group?.app.icon_hash ?? "";
        iconPath = "";
        contentY = 0;
    }
    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true
    Column {
        id: body
        width: root.width
        spacing: Theme.spacingM
        DTextField { id: groupName; objectName: "wellbeingGroupName"; width: parent.width; labelText: I18n.trFor("wellbeingInsights", "Group name") }
        StyledText { text: I18n.trFor("wellbeingInsights", "Group icon"); font.weight: Theme.fontWeightMedium }
        Column {
            width: parent.width
            Repeater {
                model: root.group?.members ?? []
                DListItem {
                    id: choice
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: Theme.iconSizeLarge + Theme.spacingM * 2
                    firstInGroup: index === 0
                    lastInGroup: index === (root.group?.members.length ?? 0) - 1
                    isSelected: !root.iconPath && !!modelData.icon_hash && root.chosenIcon === modelData.icon_hash
                    enabled: !!modelData.icon_hash && !root.busy
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.name
                    Accessible.checkable: true
                    Accessible.checked: isSelected
                    border.width: visualFocus ? Theme.outlineWidth : 0
                    border.color: Theme.primary
                    onClicked: { root.chosenIcon = modelData.icon_hash; root.iconPath = ""; }
                    Row {
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingM
                        ArchivedAppIcon { app: choice.modelData; iconSize: Theme.iconSizeLarge }
                        StyledText { anchors.verticalCenter: parent.verticalCenter; text: choice.modelData.name; color: choice.contentColor }
                    }
                }
            }
        }
        DButton { id: upload; text: I18n.trFor("wellbeingInsights", "Choose image"); iconName: "upload"; enabled: !root.busy; onClicked: picker.show("icon", I18n.trFor("wellbeingInsights", "Choose group icon"), "") }
        Row {
            spacing: Theme.spacingS
            ArchivedAppIcon { app: root.iconPath ? ({icon: "file://" + root.iconPath}) : ({icon: root.group?.members.find(member => member.icon_hash === root.chosenIcon)?.icon ?? root.group?.app.icon ?? ""}); iconSize: Theme.iconSizeLarge }
            StyledText { anchors.verticalCenter: parent.verticalCenter; text: root.iconPath ? root.iconPath.split("/").pop() : I18n.trFor("wellbeingInsights", "Selected icon"); color: Theme.surfaceVariantText }
        }
        DButton { text: I18n.trFor("wellbeingInsights", "Save changes"); enabled: !root.busy && groupName.text.trim().length > 0; onClicked: root.saveRequested(groupName.text, root.chosenIcon, root.iconPath) }
        StyledText { text: I18n.trFor("wellbeingInsights", "Apps in group"); font.weight: Theme.fontWeightMedium }
        Repeater {
            model: root.group?.members ?? []
            ArchiveSection {
                id: memberSection
                required property var modelData
                width: body.width
                Row {
                    width: parent.width
                    spacing: Theme.spacingS
                    ArchivedAppIcon { app: memberSection.modelData; iconSize: Theme.iconSizeLarge }
                    StyledText { width: Math.max(0, parent.width - Theme.iconSizeLarge - removeButton.implicitWidth - parent.spacing * 2); anchors.verticalCenter: parent.verticalCenter; text: memberSection.modelData.name; elide: Text.ElideRight }
                    DButton { id: removeButton; text: I18n.trFor("wellbeingInsights", "Separate"); variant: "tonal"; enabled: !root.busy; onClicked: root.removeRequested(memberSection.modelData) }
                }
            }
        }
    }
    ArchiveFilePicker {
        id: picker
        onChosen: (operation, path) => { root.iconPath = path; }
        onDismissed: upload.forceActiveFocus()
    }
    function handleEscape() { if (picker.opened) { picker.cancel(); return true; } return false; }
}
