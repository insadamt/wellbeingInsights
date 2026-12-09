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
    readonly property bool canSave: !busy && groupName.text.trim().length > 0
    function save() { if (canSave) saveRequested(groupName.text, chosenIcon, iconPath); }
    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true
    Column {
        id: body
        width: root.width
        spacing: Theme.spacingM
        Row {
            width: parent.width
            spacing: Theme.spacingM
            ArchivedAppIcon {
                anchors.verticalCenter: parent.verticalCenter
                app: root.iconPath ? ({icon: "file://" + root.iconPath}) : ({icon: root.group?.members.find(member => member.icon_hash === root.chosenIcon)?.icon ?? root.group?.app.icon ?? "", source_ids: root.group?.app.source_ids ?? []})
                iconSize: Theme.iconSizeLarge
            }
            DTextField { id: groupName; objectName: "wellbeingGroupName"; width: Math.max(0, parent.width - Theme.iconSizeLarge - parent.spacing); labelText: I18n.trFor("wellbeingInsights", "Group name") }
        }
        StyledText { text: I18n.trFor("wellbeingInsights", "Group icon"); font.weight: Theme.fontWeightMedium }
        Flow {
            width: parent.width
            spacing: Theme.spacingS
            Repeater {
                model: root.group?.members ?? []
                DListItem {
                    id: choice
                    required property var modelData
                    required property int index
                    width: 72
                    height: 64
                    firstInGroup: true
                    lastInGroup: true
                    isSelected: !root.iconPath && !!modelData.icon_hash && root.chosenIcon === modelData.icon_hash
                    enabled: !!modelData.icon_hash && !root.busy
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.name + " (" + modelData.id + ")"
                    Accessible.checkable: true
                    Accessible.checked: isSelected
                    border.width: visualFocus || isSelected ? Theme.outlineWidth : 0
                    border.color: Theme.primary
                    onClicked: { root.chosenIcon = modelData.icon_hash; root.iconPath = ""; }
                    ArchivedAppIcon { anchors.centerIn: parent; app: choice.modelData; iconSize: Theme.iconSizeLarge }
                    DIcon { anchors.right: parent.right; anchors.bottom: parent.bottom; name: "check_circle"; size: Theme.iconSizeSmall; color: Theme.primary; visible: choice.isSelected }
                }
            }
            DListItem {
                id: upload
                objectName: "wellbeingChooseGroupImage"
                width: 72; height: 64
                firstInGroup: true; lastInGroup: true
                enabled: !root.busy
                Accessible.role: Accessible.Button
                Accessible.name: I18n.trFor("wellbeingInsights", "Choose image")
                border.width: visualFocus ? Theme.outlineWidth : 0
                border.color: Theme.primary
                onClicked: picker.show("icon", I18n.trFor("wellbeingInsights", "Choose group icon"), "")
                DIcon { anchors.centerIn: parent; name: "upload"; size: Theme.iconSizeLarge; color: upload.contentColor }
            }
        }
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
                    Column {
                        width: Math.max(0, parent.width - Theme.iconSizeLarge - removeButton.implicitWidth - parent.spacing * 2)
                        anchors.verticalCenter: parent.verticalCenter
                        StyledText { width: parent.width; text: memberSection.modelData.name; elide: Text.ElideRight }
                        StyledText { width: parent.width; text: memberSection.modelData.id; color: Theme.withAlpha(Theme.surfaceText, 0.62); font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideMiddle }
                    }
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
