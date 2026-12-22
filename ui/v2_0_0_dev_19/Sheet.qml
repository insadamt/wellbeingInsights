// Side sheet for short tasks: the page stays visible behind it, Escape or the dimmed page closes it, and the actions
// keep their place at the bottom right. One look for every form and confirmation in the app.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Tone.js" as Tone

Controls.Popup {
    id: root
    property string title: ""
    property string primaryText: I18n.trFor("wellbeingInsights", "Save")
    property string primaryName: ""
    property bool primaryEnabled: true
    property bool danger: false
    property bool busy: false
    // Why the action is not available yet, or what went wrong; shown beside the buttons.
    property string hint: ""
    property string error: ""
    property string cancelText: I18n.trFor("wellbeingInsights", "Cancel")
    property bool hasActions: true
    // A step inside another one: Escape, the arrow and the quiet button return to that step instead of closing.
    property bool nested: false
    property Item firstField: null
    default property alias fields: form.data
    signal accepted()
    signal returned()
    parent: Controls.Overlay.overlay
    popupType: Controls.Popup.Item
    modal: true
    focus: true
    padding: 0
    width: Math.min(Theme.fontSizeMedium * 31, parent?.width ?? 0)
    height: parent?.height ?? 0
    x: I18n.isRtl ? 0 : (parent?.width ?? 0) - width
    closePolicy: busy || nested ? Controls.Popup.NoAutoClose : Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    // Keys belong to the sheet from the moment it starts to slide in: Escape must not reach the page behind it.
    onAboutToShow: Qt.callLater(() => { if (root.visible) (root.firstField ?? scroll).forceActiveFocus(); })
    function submit() { if (primaryEnabled && !busy) accepted(); }
    function dismiss() { if (busy) return; if (nested) returned(); else close(); }

    Controls.Overlay.modal: Rectangle {
        color: Theme.withAlpha(Theme.scrimColor, 0.6)
        Behavior on opacity { NumberAnimation { duration: Theme.shortDuration } }
    }
    enter: Transition {
        enabled: !DCommon.Style.reduceMotion
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.shortDuration }
        Settle { property: "x"; from: root.x + (I18n.isRtl ? -48 : 48); to: root.x }
    }
    exit: Transition {
        enabled: !DCommon.Style.reduceMotion
        NumberAnimation { property: "opacity"; to: 0; duration: Theme.shorterDuration }
    }
    background: Rectangle {
        color: Theme.surfaceContainerHigh
        topLeftRadius: I18n.isRtl ? 0 : Theme.cornerRadius
        bottomLeftRadius: topLeftRadius
        topRightRadius: I18n.isRtl ? Theme.cornerRadius : 0
        bottomRightRadius: topRightRadius
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.surfaceText, Ink.strongLine * 0.8)
    }
    contentItem: FocusScope {
        LayoutMirroring.enabled: I18n.isRtl
        LayoutMirroring.childrenInherit: true
        Keys.onEscapePressed: event => { event.accepted = root.nested; if (root.nested) root.dismiss(); }
        Item {
            id: head
            width: parent.width
            height: Theme.buttonHeightXS + Theme.spacingL * 2
            DActionButton {
                id: returnButton
                visible: root.nested
                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                iconName: I18n.isRtl ? "arrow_forward" : "arrow_back"
                enabled: !root.busy
                Accessible.name: I18n.trFor("wellbeingInsights", "Back")
                onClicked: root.dismiss()
            }
            StyledText {
                horizontalAlignment: Text.AlignLeft
                anchors.left: returnButton.visible ? returnButton.right : parent.left
                anchors.leftMargin: returnButton.visible ? Theme.spacingS : Theme.spacingXL
                anchors.right: closeButton.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.title
                font.pixelSize: Theme.fontSizeXLarge - 2
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.NoWrap
                textFormat: Text.PlainText
                Accessible.role: Accessible.Heading
            }
            DActionButton {
                id: closeButton
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                iconName: "close"
                enabled: !root.busy
                Accessible.name: I18n.trFor("wellbeingInsights", "Close")
                onClicked: root.close()
            }
        }
        DFlickable {
            id: scroll
            anchors.top: head.bottom
            anchors.bottom: foot.top
            width: parent.width
            clip: true
            contentWidth: width
            contentHeight: form.implicitHeight + Theme.spacingXL
            Column {
                id: form
                x: Theme.spacingXL
                width: scroll.width - Theme.spacingXL * 2
                spacing: Theme.spacingL
            }
            // Tabbing through a long form brings each field into view.
            Connections {
                target: root.contentItem.Window.window
                enabled: root.opened
                function onActiveFocusItemChanged() {
                    let ancestor = target?.activeFocusItem;
                    const focused = ancestor;
                    while (ancestor && ancestor !== form) ancestor = ancestor.parent;
                    if (!ancestor) return;
                    const top = focused.mapToItem(scroll.contentItem, 0, 0).y;
                    scroll.revealRange(top, top + focused.height);
                }
            }
        }
        Item {
            id: foot
            visible: root.hasActions
            anchors.bottom: parent.bottom
            width: parent.width
            height: visible ? Math.max(Theme.buttonHeightS, message.implicitHeight) + Theme.spacingL * 2 : 0
            Rectangle { width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line) }
            Caption {
                id: message
                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingXL
                anchors.right: buttons.left
                anchors.rightMargin: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                text: root.error || (root.primaryEnabled ? "" : root.hint)
                color: root.error ? Tone.increase(Theme) : Theme.withAlpha(Theme.surfaceText, Ink.secondary)
                wrapMode: Text.WordWrap
                maximumLineCount: 3
            }
            Row {
                id: buttons
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingL
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingS
                DButton { variant: "text"; textColor: Theme.surfaceText; text: root.nested ? I18n.trFor("wellbeingInsights", "Back") : root.cancelText; enabled: !root.busy; onClicked: root.dismiss() }
                DButton {
                    objectName: root.primaryName
                    text: root.primaryText
                    danger: root.danger
                    // The theme may pair a red with a text colour that cannot be read on it.
                    textColor: root.danger ? Tone.over(Theme.error) : Theme.onPrimary
                    busy: root.busy
                    enabled: root.primaryEnabled && !root.busy
                    onClicked: root.submit()
                }
            }
        }
    }
}
