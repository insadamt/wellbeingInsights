// Explicit app grouping, evidence suggestions, preview and newest-first undo; depends on catalog helper operations and DMS confirmations.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modals.Common
import "Presentation.js" as Format

DCard {
    id: root
    objectName: "wellbeingAppManager"
    required property var controller
    property var selection: ({kind: "day"})
    property string initialAppId: ""
    property bool live: true
    property string mode: "catalog"
    property string search: ""
    property int offset: 0
    property var selectedIds: initialAppId ? [initialAppId] : []
    property var catalog: null
    property var matches: null
    property var preview: null
    readonly property var undoPreview: catalog?.undo_preview ?? null
    readonly property bool reviewing: mode === "preview" || mode === "undo"
    property string catalogToken: ""
    property string suggestionsToken: ""
    property string previewToken: ""
    property string previewMembersKey: ""
    property string previewOrigin: "catalog"
    property int serial: 0
    property bool loading: false
    property bool pendingAction: false
    property int iconIndex: 0
    signal closeRequested()
    signal appRequested(string appId)
    Component.onCompleted: refreshCatalog()
    onLiveChanged: {
        if (live) { if (mode === "preview") requestPreview(); else if (mode === "suggestions") refreshSuggestions(); else refreshCatalog(); }
        else { list.stopMomentum(); list.savedY = list.contentY; }
    }
    function focusCatalog() { if (list.currentItem) list.currentItem.forceActiveFocus(); else searchField.forceActiveFocus(); }
    function selectForMerge(id) { initialAppId = id; selectedIds = [id]; mode = "catalog"; refreshCatalog(); }
    function resetForOpening() { initialAppId = ""; selectedIds = []; mode = "catalog"; searchField.text = ""; offset = 0; list.resetScroll(); }
    function handleEscape() {
        if (mode === "preview") { backFromPreview(); return true; }
        if (mode === "undo") { mode = "catalog"; return true; }
        if (selectedIds.length) { selectedIds = []; return true; }
        return false;
    }
    onSelectionChanged: if (mode === "preview") requestPreview()
    function token() { return "manager:" + Date.now() + ":" + (++serial); }
    function refreshCatalog() {
        if (!controller || !live) return;
        loading = true; catalogToken = token();
        controller.requestOperation({operation: "catalog_list", search: search, offset: offset, limit: 50, request_token: catalogToken}, "managerCatalog");
    }
    function refreshSuggestions() {
        if (!controller || !live) return;
        loading = true; suggestionsToken = token();
        controller.requestOperation({operation: "suggestions", app_id: initialAppId, offset: offset, request_token: suggestionsToken}, "managerSuggestions");
    }
    function toggleApp(id) {
        selectedIds = selectedIds.includes(id) ? selectedIds.filter(value => value !== id) : selectedIds.length < 20 ? selectedIds.concat(id) : selectedIds;
    }
    function requestPreview() {
        if (!live || selectedIds.length < 2) return;
        const members = selectedIds.slice().sort().join("|");
        if (members !== previewMembersKey) preview = null;
        previewMembersKey = members;
        if (mode !== "preview") previewOrigin = mode;
        mode = "preview"; loading = true; previewToken = token();
        controller.requestOperation(Object.assign({}, selection, {operation: "merge_preview", app_ids: selectedIds, request_token: previewToken}), "managerPreview");
    }
    function chooseSuggestion(pair) {
        if (!pair?.apps || pair.apps.length !== 2 || pendingAction) return;
        selectedIds = pair.apps.map(app => app.canonical_id);
        requestPreview();
    }
    function backFromPreview() {
        mode = previewOrigin;
        previewToken = ""; preview = null; loading = false;
        if (mode === "suggestions") refreshSuggestions(); else refreshCatalog();
    }
    function confirmMerge() {
        if (!preview || loading || pendingAction) return;
        pendingAction = true;
        controller.runAction("merge", "", true, {app_ids: selectedIds, membership_signature: preview.membership_signature, name: nameField.text, icon_hash: preview.apps[iconIndex]?.icon_hash ?? ""});
    }
    function confirmUnmerge(mergeSequence) {
        if (pendingAction) return;
        pendingAction = true;
        controller.runAction("undo_merge", "", true, {merge_seq: mergeSequence});
    }
    function accept() {
        const list = controller?.results.managerCatalog;
        if (list?.request_token === catalogToken) { catalog = list; if (mode === "catalog" || mode === "undo") loading = false; }
        const suggestions = controller?.results.managerSuggestions;
        if (suggestions?.request_token === suggestionsToken) { matches = suggestions; if (mode === "suggestions") loading = false; }
        const result = controller?.results.managerPreview;
        if (result?.request_token === previewToken && result !== preview) {
            // A refreshed preview must not overwrite the name/icon the user is editing.
            const preserveDraft = preview && preview.membership_signature === result.membership_signature;
            preview = result; loading = false;
            if (!preserveDraft) { nameField.text = result.apps[0].name; iconIndex = 0; }
        }
    }
    Connections {
        target: root.controller
        function onResultsChanged() { root.accept(); }
        function onCatalogChanged() { if (root.mode === "preview") root.requestPreview(); else if (root.mode === "suggestions") root.refreshSuggestions(); else root.refreshCatalog(); }
        function onArchiveChanged() {
            if (root.pendingAction) { root.pendingAction = false; root.selectedIds = []; root.preview = null; root.mode = "catalog"; root.offset = 0; root.refreshCatalog(); }
        }
        function onErrorMessageChanged() { if (root.controller.errorMessage) { root.loading = false; root.pendingAction = false; } }
    }
    ConfirmModal { id: confirm; objectName: "wellbeingMergeConfirmation" }
    Column {
        id: managerHeader
        width: parent.width
        spacing: Theme.spacingS
        Flow {
            width: parent.width
            spacing: Theme.spacingS
            DButton { text: I18n.trFor("wellbeingInsights", "All apps"); variant: root.mode === "catalog" ? "tonal" : "text"; onClicked: { root.mode = "catalog"; root.offset = 0; root.refreshCatalog(); } }
            DButton { text: I18n.trFor("wellbeingInsights", "Suggestions"); variant: root.mode === "suggestions" ? "tonal" : "text"; onClicked: { root.mode = "suggestions"; root.offset = 0; root.refreshSuggestions(); } }
            DButton {
                text: I18n.trFor("wellbeingInsights", "Unmerge")
                iconName: "call_split"
                variant: root.mode === "undo" ? "tonal" : "text"
                enabled: root.catalog?.undo_available === true && !root.pendingAction
                onClicked: { root.mode = "undo"; root.refreshCatalog(); }
            }
        }
        DTextField { id: searchField; objectName: "wellbeingCatalogSearch"; width: parent.width; visible: root.mode === "catalog"; leftIconName: "search"; placeholderText: I18n.trFor("wellbeingInsights", "Search apps"); onTextChanged: { root.search = text; root.offset = 0; list.resetScroll(); searchDelay.restart(); } }
        StyledText { width: parent.width; visible: !!root.controller?.errorMessage; text: root.controller?.errorMessage ?? ""; color: Theme.error; wrapMode: Text.WordWrap }
        Row { height: Theme.iconSizeSmall; opacity: root.loading || root.pendingAction ? 1 : 0; spacing: Theme.spacingS; DSpinner { width: Theme.iconSizeSmall; height: width; running: root.live && (root.loading || root.pendingAction) } StyledText { text: I18n.trFor("wellbeingInsights", "Loading…"); color: Theme.surfaceVariantText } }
    }
    DListView {
        id: list
        objectName: "wellbeingCatalogList"
        anchors.top: managerHeader.bottom
        anchors.topMargin: Theme.spacingM
        anchors.bottom: managerFooter.top
        anchors.bottomMargin: Theme.spacingM
        width: parent.width
        visible: !root.reviewing
        clip: true
        spacing: Theme.spacingXS
        fadeInitialRows: false
        model: root.mode === "suggestions" ? root.matches?.suggestions ?? [] : root.catalog?.apps ?? []
        delegate: DListItem {
            id: row
            required property var modelData
            required property int index
            // The old model can outlive a mode change until Qt replaces its delegates.
            readonly property bool suggestion: (modelData?.apps?.length ?? 0) === 2
            readonly property var app: (suggestion ? modelData.apps[0] : modelData) ?? ({})
            width: list.width
            height: Math.max(Theme.iconSizeLarge, words.implicitHeight) + Theme.spacingM * 2
            isSelected: !suggestion && root.selectedIds.includes(app.canonical_id)
            Accessible.name: suggestion ? app.name + " + " + modelData.apps[1].name : app.name ?? ""
            onClicked: { list.currentIndex = index; suggestion ? root.chooseSuggestion(modelData) : root.appRequested(app.canonical_id); }
            DActionButton {
                id: selectBox
                visible: !row.suggestion
                anchors.left: parent.left; anchors.leftMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter
                iconName: row.isSelected ? "check_box" : "check_box_outline_blank"
                iconColor: row.contentColor
                Accessible.role: Accessible.CheckBox
                Accessible.checked: row.isSelected
                tooltipText: I18n.trFor("wellbeingInsights", "Select %1 for combination").arg(row.app.name)
                onClicked: root.toggleApp(row.app.canonical_id)
            }
            ArchivedAppIcon { id: image; anchors.left: row.suggestion ? parent.left : selectBox.right; anchors.leftMargin: Theme.spacingM; anchors.verticalCenter: parent.verticalCenter; app: row.app; iconSize: Theme.iconSizeLarge }
            Column {
                id: words
                anchors.left: image.right; anchors.leftMargin: Theme.spacingM; anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - x - rowActions.width - Theme.spacingL)
                spacing: Theme.spacingXS
                StyledText { width: parent.width; text: row.suggestion ? row.app.name + " + " + row.modelData.apps[1].name : row.app.name ?? ""; color: row.contentColor; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
                StyledText { width: parent.width; text: row.suggestion ? I18n.trFor("wellbeingInsights", row.modelData.reason) : (row.app.source_ids ?? []).join(", "); color: row.supportingContentColor; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
            }
            Row {
                id: rowActions
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                DActionButton {
                    visible: row.suggestion
                    objectName: "wellbeingReviewSuggestion"
                    iconName: "merge"
                    tooltipText: I18n.trFor("wellbeingInsights", "Review suggested merge")
                    onClicked: root.chooseSuggestion(row.modelData)
                }
                DActionButton {
                    iconName: row.suggestion ? "close" : "query_stats"
                    tooltipText: row.suggestion ? I18n.trFor("wellbeingInsights", "Dismiss suggestion") : I18n.trFor("wellbeingInsights", "View statistics")
                    onClicked: row.suggestion ? root.controller.runAction("dismiss_suggestion", "", false, {app_ids: row.modelData.apps.map(app => app.canonical_id)}) : root.appRequested(row.app.canonical_id)
                }
            }
        }
        footer: StyledText { width: list.width; visible: !root.loading && list.count === 0; text: root.mode === "suggestions" ? I18n.trFor("wellbeingInsights", "No suggestions. You can select apps manually.") : I18n.trFor("wellbeingInsights", "No matching apps"); color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
    }
    DFlickable {
        anchors.top: managerHeader.bottom; anchors.topMargin: Theme.spacingM; anchors.bottom: managerFooter.top; anchors.bottomMargin: Theme.spacingM
        width: parent.width; visible: root.mode === "preview"; contentWidth: width; contentHeight: previewBody.implicitHeight; clip: true
        Column {
            id: previewBody
            width: parent.width
            spacing: Theme.spacingM
            MetricTile { width: parent.width; label: I18n.trFor("wellbeingInsights", "Combined selected period"); value: root.preview ? Format.compactDuration(root.preview.selected.current.total) : "—"; delta: root.preview?.selected.total_delta; comparison: root.preview?.selected.comparison; omitComparison: root.selection.kind === "all" }
            MetricTile { width: parent.width; label: I18n.trFor("wellbeingInsights", "Combined all time"); value: root.preview ? Format.compactDuration(root.preview.all_time.current.total) : "—"; omitComparison: true }
            DTextField { id: nameField; objectName: "wellbeingMergeName"; width: parent.width; labelText: I18n.trFor("wellbeingInsights", "Combined display name") }
            StyledText { text: I18n.trFor("wellbeingInsights", "Choose an existing icon"); color: Theme.surfaceVariantText }
            DFilterChips { width: parent.width; model: root.preview?.apps.map(app => app.name) ?? []; currentIndex: root.iconIndex; showCounts: false; onSelectionChanged: index => root.iconIndex = index }
            Repeater {
                model: root.preview?.apps ?? []
                Column {
                    id: sourceEntry
                    required property var modelData
                    width: previewBody.width
                    spacing: Theme.spacingXS
                    StyledText { width: parent.width; text: sourceEntry.modelData.name; font.weight: Theme.fontWeightMedium; wrapMode: Text.WordWrap }
                    StyledText { width: parent.width; text: sourceEntry.modelData.sources.map(source => source.raw_id + " · " + source.source + " · " + source.edition).join("\n"); font.pixelSize: Theme.fontSizeSmall; color: Theme.surfaceVariantText; wrapMode: Text.WrapAnywhere }
                }
            }
        }
    }
    MergeUndoReview {
        anchors.top: managerHeader.bottom; anchors.topMargin: Theme.spacingM
        anchors.bottom: managerFooter.top; anchors.bottomMargin: Theme.spacingM
        width: parent.width
        visible: root.mode === "undo"
        preview: root.undoPreview
    }
    Flow {
        id: managerFooter
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: Theme.spacingS
        DButton { visible: root.mode === "catalog"; enabled: root.selectedIds.length >= 2; text: I18n.trFor("wellbeingInsights", "Combine (%1)").arg(root.selectedIds.length); onClicked: root.requestPreview() }
        DButton { visible: root.mode === "catalog" && root.selectedIds.length > 0; variant: "text"; text: I18n.trFor("wellbeingInsights", "Clear selection"); onClicked: root.selectedIds = [] }
        DButton { visible: !root.reviewing; enabled: root.offset >= 50; variant: "text"; text: I18n.trFor("wellbeingInsights", "Previous"); onClicked: { list.resetScroll(); root.offset -= 50; root.mode === "catalog" ? root.refreshCatalog() : root.refreshSuggestions(); } }
        DButton { visible: !root.reviewing; enabled: root.offset + 50 < (root.mode === "catalog" ? root.catalog?.total ?? 0 : root.matches?.total ?? 0); variant: "text"; text: I18n.trFor("wellbeingInsights", "Next"); onClicked: { list.resetScroll(); root.offset += 50; root.mode === "catalog" ? root.refreshCatalog() : root.refreshSuggestions(); } }
        DButton {
            visible: root.mode === "preview"
            objectName: "wellbeingConfirmMerge"
            text: I18n.trFor("wellbeingInsights", "Combine apps")
            enabled: !!root.preview && !root.loading && !root.pendingAction
            onClicked: confirm.showWithOptions({title: I18n.trFor("wellbeingInsights", "Combine these app histories?"), message: I18n.trFor("wellbeingInsights", "Combines history and future usage from these IDs. Original records are preserved. Use Unmerge to separate them again."), confirmText: I18n.trFor("wellbeingInsights", "Combine"), onConfirm: () => root.confirmMerge()})
        }
        DButton {
            visible: root.mode === "undo"
            text: I18n.trFor("wellbeingInsights", "Unmerge group")
            iconName: "call_split"
            enabled: !!root.undoPreview && !root.loading && !root.pendingAction
            onClicked: {
                const reviewed = root.undoPreview;
                confirm.showWithOptions({title: I18n.trFor("wellbeingInsights", "Unmerge %1?").arg(reviewed.group.name), message: I18n.trFor("wellbeingInsights", "Restore these app groups, including their usage:\n%1").arg(reviewed.restored_apps.map(app => app.name + " (" + app.source_ids.join(", ") + ")").join("\n")), confirmText: I18n.trFor("wellbeingInsights", "Unmerge"), onConfirm: () => root.confirmUnmerge(reviewed.seq)});
            }
        }
        DButton { visible: root.mode === "undo"; variant: "text"; text: I18n.trFor("wellbeingInsights", "Back"); onClicked: root.mode = "catalog" }
        DButton { visible: root.mode === "preview"; variant: "text"; text: I18n.trFor("wellbeingInsights", "Back"); onClicked: root.backFromPreview() }
        DButton { visible: root.mode === "preview"; variant: "text"; text: I18n.trFor("wellbeingInsights", "Refresh"); enabled: !root.pendingAction; onClicked: root.requestPreview() }
    }
    Timer { id: searchDelay; interval: 150; onTriggered: root.refreshCatalog() }
}
