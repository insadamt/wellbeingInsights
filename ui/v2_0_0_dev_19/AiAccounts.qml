// Manual AI accounts: activity periods that attribute usage by day, unassigned activity, and dated bills.
// Usage is never assigned from bills; deleting an account removes its periods and bills, not usage.
// Unassigned days are a table with an Assign action; each account is an AiAccountCard.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Column {
    id: root
    objectName: "aiAccounts"
    property var listing: null
    property bool busy: false
    property string actionError: ""
    property string today: ""
    property string form: ""
    property var draft: null
    signal actionRequested(string operation, var draft)
    readonly property var accounts: listing?.accounts ?? []
    readonly property var unassigned: listing?.unassigned ?? []
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function begin(kind, value) { draft = value ?? {}; form = kind; }
    function completed(operation) { form = ""; draft = null; }
    function handleEscape() {
        if (form === "") return false;
        if (formLoader.item?.handleEscape()) return true;
        form = "";
        draft = null;
        return true;
    }
    function remove(operation, id, title, message) { begin("delete", {operation: operation, id: id, title: title, message: message}); }

    // ===== Forms =====
    Loader {
        id: formLoader
        width: parent.width
        active: ["account", "period", "bill"].includes(root.form)
        visible: active
        sourceComponent: AiAccountForm {
            kind: root.form
            draft: root.draft
            accounts: root.accounts
            presets: root.listing?.presets ?? []
            today: root.today
            vatBp: root.listing?.vat_bp ?? 2000
            busy: root.busy
            error: root.actionError
            onSaved: (operation, payload) => root.actionRequested(operation, payload)
            onCancelled: root.handleEscape()
        }
    }
    DCard {
        objectName: "aiDeleteConfirmation"
        width: parent.width
        visible: root.form === "delete"
        implicitHeight: deleteBody.implicitHeight + 2 * pad
        Column {
            id: deleteBody
            width: parent.width
            spacing: Theme.spacingS
            StyledText { width: parent.width; text: root.draft?.title ?? ""; textFormat: Text.PlainText; font.weight: Theme.fontWeightMedium; wrapMode: Text.Wrap }
            StyledText { width: parent.width; text: root.draft?.message ?? ""; color: Theme.withAlpha(Theme.surfaceText, 0.62); wrapMode: Text.Wrap }
            StyledText { width: parent.width; visible: root.actionError !== ""; text: root.actionError; color: Theme.error; wrapMode: Text.Wrap }
            Flow {
                width: parent.width
                spacing: Theme.spacingS
                DButton { variant: "text"; buttonHeight: Theme.buttonHeightXS; text: root.tr("Cancel"); enabled: !root.busy; onClicked: root.handleEscape() }
                DButton {
                    objectName: "aiDeleteConfirm"
                    variant: "filled"
                    danger: true
                    buttonHeight: Theme.buttonHeightXS
                    iconName: "delete_outline"
                    text: root.tr("Delete")
                    enabled: !root.busy
                    onClicked: root.actionRequested(root.draft.operation, {id: root.draft.id})
                }
            }
        }
    }

    // ===== Unassigned activity =====
    DCard {
        objectName: "aiUnassigned"
        width: parent.width
        visible: root.form === "" && root.unassigned.length > 0
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
        implicitHeight: gapTable.implicitHeight + pad * 2
        DataTable {
            id: gapTable
            width: parent.width
            title: root.tr("Unassigned activity")
            notes: [root.tr(root.accounts.length > 0 ? "Days with usage that no account covers" : "Add an account to assign this activity")]
            trailingWidth: Theme.fontSizeMedium * 7
            columns: [{label: ""}, {label: root.tr("From"), width: 7.5, priority: 2}, {label: root.tr("To"), width: 7.5, priority: 3},
                      {label: root.tr("Days"), width: 4, priority: 1}, {label: root.tr("Responses"), width: 6.5}]
            rows: root.unassigned.map(gap => Object.assign({}, gap, {
                objectName: "aiUnassignedRow", icon: Ai.agentIcon(gap.provider),
                cells: [Ai.agentName(gap.provider), Ai.dateLabel(gap.start), gap.end ? Ai.dateLabel(gap.end) : root.tr("Ongoing"),
                        Ai.count(Ai.dayCount(gap.start, gap.end, root.today)), Ai.count(gap.responses)],
                action: {objectName: "aiAssign", icon: "assignment_ind", text: root.tr("Assign"), enabled: root.accounts.length > 0 && !root.busy}
            }))
            onActionClicked: row => root.begin("period", {provider: row.provider, start: row.start, end: row.end})
        }
    }

    // ===== Accounts =====
    DCard {
        objectName: "aiNoAccounts"
        width: parent.width
        visible: root.form === "" && root.accounts.length === 0
        implicitHeight: emptyBody.implicitHeight + pad * 2
        Column {
            id: emptyBody
            width: parent.width
            spacing: Theme.spacingM
            DIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "manage_accounts"; size: Theme.iconSizeLarge * 1.5; color: Theme.withAlpha(Theme.surfaceText, 0.62) }
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("No accounts yet")
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                wrapMode: Text.Wrap
            }
            DButton {
                objectName: "aiEmptyAddAccount"
                anchors.horizontalCenter: parent.horizontalCenter
                buttonHeight: Theme.buttonHeightXS
                variant: "tonal"
                iconName: "add"
                text: root.tr("Add account")
                enabled: !root.busy
                onClicked: root.begin("account", null)
            }
        }
    }
    Repeater {
        model: root.form === "" ? root.accounts : []
        AiAccountCard {
            required property var modelData
            width: root.width
            account: modelData
            today: root.today
            busy: root.busy
            onEditRequested: (kind, draft) => root.begin(kind, draft)
            onDeleteRequested: (operation, id, title, message) => root.remove(operation, id, title, message)
        }
    }
}
