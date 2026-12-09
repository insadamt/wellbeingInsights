// App catalog, grouping, suggestions and selective group reversal; depends on catalog operations and DMS confirmations.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modals.Common
import "Presentation.js" as Format
import "AppSearch.js" as Search
DCard {
    id: root
    objectName: "wellbeingAppManager"
    pad: 0
    color: "transparent"
    border.width: 0
    property int savedTotal: -1
    required property var controller
    property var selection: ({kind: "day"})
    property string initialAppId: ""
    property bool live: true
    property string mode: "catalog"
    property string search: ""
    readonly property string searchKey: Search.normalize(search)
    property string requestedSearch: ""
    property string catalogSearch: ""
    readonly property bool catalogUpdating: searchKey !== catalogSearch || offset !== (catalog?.offset ?? 0)
    property int offset: 0
    property var selectedIds: initialAppId ? [initialAppId] : []
    property bool selecting: false
    readonly property bool selectingApps: mode === "catalog" && (selecting || selectedIds.length > 0)
    readonly property bool compactCatalog: width < Theme.fontSizeMedium * 39
    readonly property int pageSize: 50
    readonly property int totalRows: (mode === "suggestions" ? matches?.total : mode === "groups" ? groups?.total : catalog?.total) ?? 0
    property var catalog: null
    property var matches: null
    property var groups: null
    property var preview: null
    property var editedGroup: null
    readonly property bool reviewing: mode === "preview" || mode === "undo"
    property bool externalBack: false
    signal externalBackFocusRequested()
    readonly property string backDestination: mode === "undo"
        ? I18n.trFor("wellbeingInsights", "Back to merged groups")
        : mode === "preview" ? I18n.trFor("wellbeingInsights", previewOrigin === "suggestions" ? "Back to Suggestions" : "Back to Apps") : ""
    property string catalogToken: ""
    property string appliedCatalogToken: ""
    property var inspectionPosition: null
    function rememberCatalogPosition() {
        list.stopMomentum();
        inspectionPosition = { y: list.contentY, index: list.currentIndex };
        list.savedY = inspectionPosition.y;
    }
    function returnToCatalogPosition() {
        const saved = inspectionPosition;
        inspectionPosition = null;
        if (!saved) { focusCatalog(); return; }
        list.savedY = saved.y;
        list.currentIndex = saved.index;
        focusCatalog();
        list.contentY = saved.y;
        Qt.callLater(() => {
            if (root.live && !root.inspectionPosition) {
                list.savedY = saved.y;
                list.contentY = saved.y;
            }
        });
    }
    property string suggestionsToken: ""
    property string groupsToken: ""
    property string previewToken: ""
    property string previewMembersKey: ""
    property string previewOrigin: "catalog"
    property var previewIds: []
    property int serial: 0
    property bool loading: false
    property string actionToken: ""
    readonly property bool pendingAction: actionToken !== ""
    property int iconIndex: 0
    readonly property var iconApps: preview?.apps ?? []
    readonly property bool canConfirmMerge: !!preview && preview.request_token === previewToken && !loading && !pendingAction
    signal closeRequested()
    signal appRequested(string appId)
    Component.onCompleted: refreshCatalog()
    onLiveChanged: {
        if (live) { if (mode === "preview") requestPreview(); else refreshBrowser(); }
        else { list.stopMomentum(); list.savedY = inspectionPosition?.y ?? list.contentY; }
    }
    function focusCatalog() { if (list.currentItem) list.currentItem.forceActiveFocus(); else searchField.forceActiveFocus(); }
    function focusSearch() {
        if (reviewing) return;
        if (mode !== "catalog") showBrowser("catalog");
        searchField.focusSearch();
    }
    function submitSearch() {
        if (searchDelay.running || catalogUpdating && !loading) { refreshCatalog(); return; }
        if (loading || !searchKey || !catalog?.apps.length) return;
        const firstApp = catalog.apps[0];
        list.currentIndex = 0;
        if (selectingApps) toggleApp(firstApp.canonical_id);
        else appRequested(firstApp.canonical_id);
    }
    function selectForMerge(id) {
        initialAppId = id;
        selectedIds = [id];
        selecting = true;
        searchField.text = "";
        showBrowser("catalog");
        searchField.forceActiveFocus();
    }
    function resetForOpening() { clearSelection(); mode = "catalog"; searchField.text = ""; offset = 0; list.resetScroll(); }
    function clearSelection() { initialAppId = ""; selectedIds = []; selecting = false; }
    function refreshBrowser() {
        if (mode === "suggestions") refreshSuggestions(); else if (mode === "groups") refreshGroups(); else if (mode === "catalog") refreshCatalog();
    }
    function showBrowser(next) {
        mode = next;
        offset = 0;
        list.resetScroll();
        refreshBrowser();
    }
    function goToPage(page) {
        offset = (page - 1) * pageSize;
        list.resetScroll();
        refreshBrowser();
    }
    function handleEscape() {
        if (mode === "preview") { backFromPreview(); return true; }
        if (mode === "undo") { if (groupEditor.handleEscape()) return true; closeUndo(); return true; }
        if (searchField.getActiveFocus() && search !== "") { searchField.clear(); return true; }
        if (selectingApps) { clearSelection(); startSelection.forceActiveFocus(); return true; }
        return false;
    }
    onSearchKeyChanged: {
        catalogToken = "";
        offset = 0;
        list.currentIndex = -1;
        list.resetScroll();
        if (searchKey) searchDelay.restart();
        else if (mode === "catalog") refreshCatalog();
    }
    onSelectionChanged: if (mode === "preview") requestPreview()
    function token() { return "manager:" + Date.now() + ":" + (++serial); }
    function refreshCatalog() {
        if (!controller || !live) return;
        searchDelay.stop();
        loading = true; catalogToken = token();
        requestedSearch = searchKey;
        controller.requestOperation({operation: "catalog_list", search: requestedSearch, offset: offset, limit: pageSize, request_token: catalogToken}, "managerCatalog");
    }
    function refreshSuggestions(background = false) {
        if (!controller || !live) return;
        if (!background) loading = true;
        suggestionsToken = token();
        controller.requestOperation({operation: "suggestions", app_id: background ? "" : initialAppId, offset: background ? 0 : offset, request_token: suggestionsToken}, "managerSuggestions");
    }
    function refreshGroups(background = false) {
        if (!controller || !live) return;
        if (!background) loading = true;
        groupsToken = token();
        controller.requestOperation({operation: "merged_groups", offset: background ? 0 : offset, limit: pageSize, request_token: groupsToken}, "managerGroups");
    }
    function reviewGroup(group) {
        if (!group?.app || pendingAction) return;
        editedGroup = group;
        mode = "undo";
        groupEditor.reset();
        if (externalBack) externalBackFocusRequested(); else undoBack.forceActiveFocus();
    }
    function toggleApp(id) {
        selectedIds = selectedIds.includes(id) ? selectedIds.filter(value => value !== id) : selectedIds.length < 20 ? selectedIds.concat(id) : selectedIds;
    }
    function requestPreview(ids = mode === "preview" ? previewIds : selectedIds) {
        if (!live || ids.length < 2) return;
        const members = ids.slice().sort().join("|");
        if (members !== previewMembersKey) preview = null;
        previewMembersKey = members;
        previewIds = ids;
        if (mode !== "preview") {
            previewOrigin = mode;
            mode = "preview";
            previewScroll.contentY = 0;
            if (externalBack) externalBackFocusRequested(); else previewBack.forceActiveFocus();
        }
        loading = true; previewToken = token();
        controller.requestOperation(Object.assign({}, selection, {operation: "merge_preview", metric: controller?.metric ?? "screen_time", app_ids: previewIds, request_token: previewToken}), "managerPreview");
    }
    function chooseSuggestion(pair) {
        if (!pair?.apps || pair.apps.length !== 2 || pendingAction) return;
        requestPreview(pair.apps.map(app => app.canonical_id));
    }
    function backFromPreview() {
        mode = previewOrigin;
        previewToken = ""; preview = null; loading = false;
        refreshBrowser();
        if (mode === "suggestions") suggestionsButton.forceActiveFocus(); else combineSelection.forceActiveFocus();
    }
    function closeUndo() {
        mode = "groups";
        editedGroup = null;
        refreshGroups();
        groupsButton.forceActiveFocus();
    }
    function confirmMerge() {
        if (!canConfirmMerge) return;
        const chosen = iconApps[iconIndex];
        const ids = chosen ? [chosen.canonical_id, ...previewIds.filter(id => id !== chosen.canonical_id && !chosen.source_ids.includes(id))] : previewIds;
        actionToken = controller.runAction("merge", "", true, {app_ids: ids, membership_signature: preview.membership_signature, name: nameField.text, icon_hash: chosen?.icon_hash ?? ""});
    }
    function accept() {
        const list = controller?.results.managerCatalog;
        if (list && list.request_token === catalogToken && list.request_token !== appliedCatalogToken) {
            appliedCatalogToken = list.request_token;
            catalogSearch = requestedSearch;
            catalog = list;
            if (!catalogSearch) savedTotal = list.total;
            if (live && mode === "catalog") {
                if (!suggestionsToken) refreshSuggestions(true);
                if (!groupsToken) refreshGroups(true);
            }
            if (mode === "catalog" || mode === "undo") loading = false;
        }
        const suggestions = controller?.results.managerSuggestions;
        if (suggestions?.request_token === suggestionsToken) { matches = suggestions; if (mode === "suggestions") loading = false; }
        const foundGroups = controller?.results.managerGroups;
        if (foundGroups?.request_token === groupsToken) { groups = foundGroups; if (mode === "groups") loading = false; }
        const result = controller?.results.managerPreview;
        if (result?.request_token === previewToken && result !== preview) {
            // A refreshed preview must not overwrite the name/icon the user is editing.
            const preserveDraft = preview && preview.membership_signature === result.membership_signature;
            const previousIcon = preserveDraft ? iconApps[iconIndex]?.canonical_id : "";
            preview = result; loading = false;
            if (!preserveDraft) nameField.text = result.apps[0].name;
            iconIndex = Math.max(0, iconApps.findIndex(app => app.canonical_id === previousIcon));
        }
    }
    Connections {
        target: root.controller
        function onResultsChanged() { root.accept(); }
        function onCatalogChanged() {
            if (root.pendingAction) return;
            if (root.mode === "preview") root.requestPreview();
            else {
                root.refreshBrowser();
                if (root.mode !== "suggestions") root.refreshSuggestions(true);
                if (root.mode !== "groups") root.refreshGroups(true);
            }
        }
        function onActionCompleted(operation, result, requestToken) {
            if (requestToken !== root.actionToken) return;
            root.actionToken = "";
            root.clearSelection();
            root.preview = null;
            const destination = ["undo_merge", "update_group", "remove_group_member"].includes(operation) ? "groups" : "catalog";
            root.showBrowser(destination);
            root.refreshSuggestions(true);
            if (destination !== "groups") root.refreshGroups(true);
            if (root.live) { if (destination === "groups") groupsButton.forceActiveFocus(); else searchField.forceActiveFocus(); }
        }
        function onActionFailed(operation, error, requestToken) {
            if (requestToken === root.actionToken) root.actionToken = "";
        }
        function onErrorMessageChanged() { if (root.controller.errorMessage) root.loading = false; }
    }
    ConfirmModal { id: confirm; objectName: "wellbeingMergeConfirmation" }
    Column {
        id: managerHeader
        width: parent.width
        spacing: Math.max(10, Theme.spacingS)
        Item {
            id: catalogHeading
            objectName: "wellbeingCatalogHeading"
            width: parent.width
            visible: !root.reviewing
            height: Math.max(headingCopy.implicitHeight, startSelection.visible ? startSelection.height : 0)
            Column {
                id: headingCopy
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - (startSelection.visible ? startSelection.width + Theme.spacingS : 0))
                spacing: 3
                StyledText {
                    width: parent.width
                    text: I18n.trFor("wellbeingInsights", "Apps")
                    font.pixelSize: Theme.fontSizeXLarge
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    objectName: "wellbeingSavedAppCount"
                    width: parent.width
                    visible: root.savedTotal >= 0
                    text: I18n.trFor("wellbeingInsights", "%1 saved apps").arg(root.savedTotal)
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }
            }
            DButton {
                id: startSelection
                objectName: "wellbeingStartSelection"
                visible: !root.selectingApps && root.mode === "catalog"
                enabled: root.savedTotal > 0 || root.totalRows > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                maximumWidth: Math.max(0, parent.width * 0.56)
                minimumWidth: 0
                iconSize: Theme.iconSizeSmall
                buttonHeight: Math.max(34, Theme.buttonHeightXS)
                iconName: "merge"
                variant: "filled"
                text: I18n.trFor("wellbeingInsights", "Merge apps")
                onClicked: { root.selecting = true; root.focusCatalog(); }
            }
        }
        Flow {
            width: parent.width
            visible: root.reviewing
            spacing: Theme.spacingS
            ActivityBackButton { id: undoBack; visible: !root.externalBack && root.mode === "undo"; destinationLabel: I18n.trFor("wellbeingInsights", "Back to merged groups"); onClicked: root.closeUndo() }
            ActivityBackButton { id: previewBack; visible: !root.externalBack && root.mode === "preview"; destinationLabel: I18n.trFor("wellbeingInsights", root.previewOrigin === "suggestions" ? "Back to Suggestions" : "Back to Apps"); onClicked: root.backFromPreview() }
            DButton { objectName: "wellbeingSaveGroup"; visible: root.mode === "undo"; text: I18n.trFor("wellbeingInsights", "Save changes"); enabled: groupEditor.canSave; onClicked: groupEditor.save() }
        }
        Rectangle {
            width: parent.width
            visible: !root.reviewing
            height: navigationTabs.implicitHeight + Theme.spacingXS * 2
            radius: 15
            color: Qt.tint(Theme.surface, Theme.withAlpha(Theme.surfaceText, 0.07))
            Flow {
                id: navigationTabs
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Theme.spacingXS
                spacing: Theme.spacingXS
                DButton {
                    maximumWidth: parent.width
                    wrapText: true
                    buttonHeight: Theme.buttonHeightXS
                    text: I18n.trFor("wellbeingInsights", "All apps")
                    textColor: root.mode === "catalog" ? Theme.onPrimary : Theme.withAlpha(Theme.surfaceText, 0.62)
                    variant: root.mode === "catalog" ? "filled" : "text"
                    Accessible.selected: root.mode === "catalog"
                    onClicked: if (root.mode !== "catalog") root.showBrowser("catalog")
                }
                DButton {
                    id: suggestionsButton
                    maximumWidth: parent.width
                    wrapText: true
                    buttonHeight: Theme.buttonHeightXS
                    text: root.matches ? I18n.trFor("wellbeingInsights", "Suggestions (%1)").arg(root.matches.total) : I18n.trFor("wellbeingInsights", "Suggestions")
                    variant: root.mode === "suggestions" ? "filled" : "text"
                    textColor: root.mode === "suggestions" ? Theme.onPrimary : Theme.withAlpha(Theme.surfaceText, 0.62)
                    Accessible.selected: root.mode === "suggestions"
                    onClicked: if (root.mode !== "suggestions") root.showBrowser("suggestions")
                }
                DButton {
                    id: groupsButton
                    objectName: "wellbeingMergedGroupsTab"
                    maximumWidth: parent.width
                    wrapText: true
                    buttonHeight: Theme.buttonHeightXS
                    text: root.groups ? I18n.trFor("wellbeingInsights", "Merged groups (%1)").arg(root.groups.total) : I18n.trFor("wellbeingInsights", "Merged groups")
                    variant: root.mode === "groups" ? "filled" : "text"
                    textColor: root.mode === "groups" ? Theme.onPrimary : Theme.withAlpha(Theme.surfaceText, 0.62)
                    Accessible.selected: root.mode === "groups"
                    onClicked: if (root.mode !== "groups") root.showBrowser("groups")
                }
            }
        }
        Item {
            id: catalogTools
            objectName: "wellbeingCatalogTools"
            width: parent.width
            visible: root.mode === "catalog"
            readonly property real fieldHeight: Math.max(42, Theme.buttonHeightXS)
            height: visible ? fieldHeight : 0
            AppSearchField {
                id: searchField
                objectName: "wellbeingCatalogSearch"
                anchors.left: parent.left
                anchors.top: parent.top
                width: parent.width
                outlined: true
                height: catalogTools.fieldHeight
                controlHeight: catalogTools.fieldHeight
                placeholderText: I18n.trFor("wellbeingInsights", "Search apps")
                onTextChanged: root.search = text
                onAccepted: root.submitSearch()
            }

        }
        Rectangle {
            id: selectionPanel
            width: parent.width
            visible: root.selectingApps
            height: selectionBody.implicitHeight + Theme.spacingS * 2
            radius: Theme.cornerRadius
            color: Theme.withAlpha(Theme.primary, 0.10)
            border.width: Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.primary, 0.32)
            Flow {
                id: selectionBody
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Theme.spacingS
                spacing: Theme.spacingXS
                StyledText {
                    width: root.compactCatalog ? parent.width : Math.min(implicitWidth, parent.width)
                    wrapMode: Text.WordWrap
                    text: root.selectedIds.length < 2
                        ? I18n.trFor("wellbeingInsights", "Pick 2 or more apps below (%1 selected)").arg(root.selectedIds.length)
                        : I18n.trFor("wellbeingInsights", "%1 apps selected").arg(root.selectedIds.length)
                    color: Theme.surfaceText
                    font.weight: Theme.fontWeightMedium
                    verticalAlignment: Text.AlignVCenter
                    height: Math.max(implicitHeight, combineSelection.height)
                }
                DButton {
                    id: combineSelection
                    objectName: "wellbeingReviewSelection"
                    enabled: root.selectedIds.length >= 2
                    maximumWidth: parent.width
                    wrapText: true
                    buttonHeight: Theme.buttonHeightXS
                    variant: "filled"
                    text: I18n.trFor("wellbeingInsights", "Review selection (%1)").arg(root.selectedIds.length)
                    onClicked: root.requestPreview()
                }
                DButton {
                    maximumWidth: parent.width
                    wrapText: true
                    buttonHeight: Theme.buttonHeightXS
                    variant: "text"
                    text: I18n.trFor("wellbeingInsights", "Cancel")
                    onClicked: { root.clearSelection(); startSelection.forceActiveFocus(); }
                }
            }
        }
        StyledText { width: parent.width; visible: !!root.controller?.errorMessage; text: root.controller?.errorMessage ?? ""; color: Theme.error; wrapMode: Text.WordWrap }
        Row {
            visible: root.loading || root.pendingAction || searchDelay.running
            spacing: Theme.spacingS
            DSpinner { width: Theme.iconSizeSmall; height: width; running: root.live && parent.visible }
            StyledText { text: root.mode === "catalog" && root.searchKey ? I18n.trFor("wellbeingInsights", "Searching…") : I18n.trFor("wellbeingInsights", "Loading…"); color: Theme.withAlpha(Theme.surfaceText, 0.62) }
        }
    }
    DListView {
        id: list
        objectName: "wellbeingCatalogList"
        anchors.top: managerHeader.bottom
        anchors.topMargin: Theme.spacingS
        anchors.bottom: managerFooter.top
        anchors.bottomMargin: managerFooter.implicitHeight > 0 ? Theme.spacingS : 0
        width: parent.width
        visible: !root.reviewing
        clip: true
        spacing: Math.max(8, Theme.spacingS)
        fadeInitialRows: false
        model: root.mode === "suggestions" ? root.matches?.suggestions ?? [] : root.mode === "groups" ? root.groups?.groups ?? []
            : root.catalogUpdating && !root.reviewing ? [] : root.catalog?.apps ?? []
        delegate: DListItem {
            id: row
            required property var modelData
            required property int index
            // The old model can outlive a mode change until Qt replaces its delegates.
            readonly property bool suggestion: (modelData?.apps?.length ?? 0) === 2
            readonly property bool group: !!modelData?.app
            readonly property var app: (suggestion ? modelData.apps[0] : group ? modelData.app : modelData) ?? ({})
            readonly property bool stackActions: suggestion && root.compactCatalog
            readonly property real rowPadding: 9
            readonly property real glyphSize: width < 350 ? 36 : 40
            readonly property real mainHeight: Math.max(image.height, words.implicitHeight,
                selectBox.visible ? selectBox.height : 0, stackActions ? 0 : rowActions.implicitHeight)
            width: list.width
            height: Math.max(width < 350 ? 56 : 64, mainHeight + rowPadding * 2
                + (stackActions ? rowActions.implicitHeight + Theme.spacingXS : 0))
            firstInGroup: true
            lastInGroup: true
            topLeftRadius: 13
            bottomLeftRadius: 13
            surfaceColor: Qt.tint(Theme.surface, Theme.withAlpha(Theme.surfaceText, 0.085))
            border.width: visualFocus ? Theme.outlineWidth : 0
            border.color: Theme.primary
            isSelected: !suggestion && root.selectedIds.includes(app.canonical_id)
            Accessible.name: suggestion ? app.name + " + " + modelData.apps[1].name : app.name ?? ""
            Accessible.description: suggestion ? I18n.trFor("wellbeingInsights", "Review suggested combination") : group ? I18n.trFor("wellbeingInsights", "Review merged group") : root.selectingApps ? I18n.trFor("wellbeingInsights", "Select for combination") : I18n.trFor("wellbeingInsights", "View statistics")
            onClicked: {
                list.currentIndex = index;
                if (suggestion) root.chooseSuggestion(modelData);
                else if (group) root.reviewGroup(modelData);
                else if (root.selectingApps) root.toggleApp(app.canonical_id);
                else root.appRequested(app.canonical_id);
            }
            DActionButton {
                id: selectBox
                visible: !row.suggestion && root.selectingApps
                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingS
                y: (parent.height - height) / 2
                iconName: row.isSelected ? "check_box" : "check_box_outline_blank"
                iconColor: row.contentColor
                Accessible.role: Accessible.CheckBox
                Accessible.checkable: true
                Accessible.checked: row.isSelected
                tooltipText: row.isSelected ? I18n.trFor("wellbeingInsights", "Deselect %1").arg(row.app.name) : I18n.trFor("wellbeingInsights", "Select %1").arg(row.app.name)
                onClicked: { list.currentIndex = row.index; root.toggleApp(row.app.canonical_id); }
            }
            Rectangle {
                id: image
                anchors.left: selectBox.visible ? selectBox.right : parent.left
                anchors.leftMargin: selectBox.visible ? Theme.spacingXS : 13
                y: row.stackActions ? row.rowPadding + (row.mainHeight - height) / 2 : (parent.height - height) / 2
                width: row.glyphSize
                height: width
                radius: 10
                color: Theme.withAlpha(Theme.surfaceText, 0.08)
                ArchivedAppIcon {
                    anchors.centerIn: parent
                    width: iconSize
                    height: iconSize
                    app: row.app
                    iconSize: row.glyphSize - 14
                }
            }
            Column {
                id: words
                anchors.left: image.right
                anchors.leftMargin: Theme.spacingS
                y: row.stackActions ? row.rowPadding + (row.mainHeight - height) / 2 : (parent.height - height) / 2
                width: Math.max(0, parent.width - x - (row.stackActions ? 0 : rowActions.width) - Theme.spacingL)
                spacing: Theme.spacingXS
                StyledText { width: parent.width; text: row.suggestion ? row.app.name + " + " + row.modelData.apps[1].name : row.app.name ?? ""; color: row.contentColor; textFormat: Text.PlainText; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
                StyledText {
                    objectName: "wellbeingCatalogRowSubtitle"
                    width: parent.width
                    visible: text !== ""
                    text: row.suggestion ? I18n.trFor("wellbeingInsights", row.modelData.reason)
                        : (row.app.source_ids?.length ?? 0) > 1
                          ? I18n.trFor("wellbeingInsights", "%1 sources").arg(row.app.source_ids.length)
                          : ""
                    color: row.supportingContentColor
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }
            }
            Row {
                id: rowActions
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingS
                y: row.stackActions ? row.rowPadding + row.mainHeight + Theme.spacingXS
                    : (parent.height - height) / 2
                spacing: Theme.spacingXS
                DButton {
                    visible: row.suggestion
                    objectName: "wellbeingReviewSuggestion"
                    buttonHeight: Theme.buttonHeightXS
                    maximumWidth: row.width * (row.stackActions ? 0.43 : 0.23)
                    wrapText: true
                    text: I18n.trFor("wellbeingInsights", "Review")
                    variant: "tonal"
                    onClicked: { list.currentIndex = row.index; root.chooseSuggestion(row.modelData); }
                }
                DButton {
                    visible: row.suggestion
                    buttonHeight: Theme.buttonHeightXS
                    maximumWidth: row.width * (row.stackActions ? 0.43 : 0.23)
                    wrapText: true
                    text: I18n.trFor("wellbeingInsights", "Dismiss")
                    variant: "text"
                    onClicked: root.controller.runAction("dismiss_suggestion", "", false, {app_ids: row.modelData.apps.map(app => app.canonical_id)})
                }
                DIcon {
                    visible: !row.suggestion && !root.selectingApps
                    anchors.verticalCenter: parent.verticalCenter
                    name: I18n.isRtl ? "chevron_left" : "chevron_right"
                    size: Theme.iconSizeSmall
                    color: row.supportingContentColor
                }
            }
        }
        footer: Item {
            width: list.width
            visible: !root.loading && list.count === 0 && (root.mode !== "catalog" || !root.catalogUpdating)
            height: visible ? emptyLabel.implicitHeight + Theme.spacingM * 2 : 0
            StyledText {
                id: emptyLabel
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: root.mode === "suggestions" ? I18n.trFor("wellbeingInsights", "No suggestions")
                    : root.mode === "groups" ? I18n.trFor("wellbeingInsights", "No merged groups")
                    : root.searchKey ? I18n.trFor("wellbeingInsights", "No matching apps") : I18n.trFor("wellbeingInsights", "No apps in the archive yet")
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                wrapMode: Text.WordWrap
            }
        }
    }
    DFlickable {
        id: previewScroll
        anchors.top: managerHeader.bottom; anchors.topMargin: Theme.spacingM; anchors.bottom: managerFooter.top; anchors.bottomMargin: Theme.spacingM
        width: parent.width; visible: root.mode === "preview"; contentWidth: width; contentHeight: previewBody.implicitHeight; clip: true
        Column {
            id: previewBody
            width: parent.width
            spacing: Theme.spacingM
            Grid {
                width: parent.width
                columns: width >= 480 ? 2 : 1
                spacing: Theme.spacingS
                readonly property real cardWidth: (width - spacing * (columns - 1)) / columns
                MetricTile { width: parent.cardWidth; prominent: true; label: I18n.trFor("wellbeingInsights", "Combined selected period"); value: Format.reportValue(root.preview?.selected, "total"); period: root.preview?.selected.period ?? root.selection.kind; metric: root.preview?.selected.metric ?? "screen_time"; delta: root.preview?.selected.total_delta; comparison: root.preview?.selected.comparison; omitComparison: root.selection.kind === "all" }
                MetricTile { width: parent.cardWidth; label: I18n.trFor("wellbeingInsights", "Combined all time"); value: Format.reportValue(root.preview?.all_time, "total"); omitComparison: true }
            }
            DTextField { id: nameField; objectName: "wellbeingMergeName"; width: parent.width; labelText: I18n.trFor("wellbeingInsights", "Combined display name") }
            StyledText {
                visible: root.iconApps.length > 0
                text: I18n.trFor("wellbeingInsights", "Combined app icon")
                font.weight: Theme.fontWeightMedium
            }
            Column {
                width: parent.width
                visible: root.iconApps.length > 0
                spacing: Theme.spacingXS
                Repeater {
                    model: root.iconApps
                    DListItem {
                        id: iconChoice
                        required property var modelData
                        required property int index
                        readonly property string sourceIds: modelData.source_ids.join(", ")
                        objectName: "wellbeingMergeIcon" + index
                        width: parent.width
                        height: Math.max(Theme.iconSizeLarge, iconLabel.implicitHeight) + Theme.spacingM * 2
                        firstInGroup: index === 0
                        lastInGroup: index === root.iconApps.length - 1
                        isSelected: index === root.iconIndex
                        border.width: visualFocus ? Theme.outlineWidth : 0
                        border.color: Theme.primary
                        Accessible.role: Accessible.RadioButton
                        Accessible.checkable: true
                        Accessible.checked: isSelected
                        Accessible.name: modelData.name + " (" + sourceIds + ")"
                        onClicked: root.iconIndex = index
                        onActiveFocusChanged: {
                            if (!activeFocus) return;
                            const top = mapToItem(previewScroll.contentItem, 0, 0).y;
                            previewScroll.revealRange(top, top + height);
                        }
                        Row {
                            anchors.fill: parent
                            anchors.margins: Theme.spacingM
                            spacing: Theme.spacingM
                            ArchivedAppIcon {
                                app: iconChoice.modelData
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Column {
                                id: iconLabel
                                width: Math.max(0, parent.width - Theme.iconSizeLarge - Theme.iconSizeMedium - parent.spacing * 2)
                                anchors.verticalCenter: parent.verticalCenter
                                StyledText { width: parent.width; text: iconChoice.modelData.name; color: iconChoice.contentColor; wrapMode: Text.Wrap }
                                StyledText { width: parent.width; text: iconChoice.sourceIds; color: iconChoice.supportingContentColor; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.Wrap }
                            }
                            DIcon {
                                name: iconChoice.isSelected ? "radio_button_checked" : "radio_button_unchecked"
                                size: Theme.iconSizeMedium
                                color: iconChoice.contentColor
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
            }
            Repeater {
                model: root.preview?.apps ?? []
                ArchiveSection {
                    id: sourceEntry
                    required property var modelData
                    width: previewBody.width
                    title: sourceEntry.modelData.name
                    StyledText {
                        width: parent.width
                        text: sourceEntry.modelData.sources.map(source => source.raw_id + " · " + source.source + " · " + source.edition).join("\n")
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }
        }
    }
    GroupEditor {
        id: groupEditor
        anchors.top: managerHeader.bottom; anchors.topMargin: Theme.spacingM
        anchors.bottom: managerFooter.top; anchors.bottomMargin: Theme.spacingM
        width: parent.width
        visible: root.mode === "undo"
        group: root.editedGroup
        busy: root.pendingAction
        onSaveRequested: (name, iconHash, iconPath) => {
            root.actionToken = root.controller.runAction("update_group", "", false, {group_id: root.editedGroup.app.canonical_id, membership_signature: root.editedGroup.membership_signature, name: name, icon_hash: iconHash, icon_path: iconPath});
        }
        onRemoveRequested: member => confirm.showWithOptions({title: I18n.trFor("wellbeingInsights", "Separate %1?").arg(member.name), message: I18n.trFor("wellbeingInsights", "Its recorded usage will appear separately."), confirmText: I18n.trFor("wellbeingInsights", "Separate"), onConfirm: () => { root.actionToken = root.controller.runAction("remove_group_member", "", true, {group_id: root.editedGroup.app.canonical_id, membership_signature: root.editedGroup.membership_signature, source_id: member.id}); }})
    }
    Flow {
        id: managerFooter
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: Theme.spacingS
        PageNumbers {
            objectName: "wellbeingPagination"; visible: !root.reviewing && pageCount > 1
            total: root.totalRows; pageSize: root.pageSize; offset: root.offset
            busy: root.loading || root.pendingAction
            onPageRequested: page => root.goToPage(page)
        }
        DButton {
            visible: root.mode === "preview"
            objectName: "wellbeingConfirmMerge"
            variant: "filled"
            iconName: "merge"
            text: I18n.trFor("wellbeingInsights", "Combine apps")
            enabled: root.canConfirmMerge
            onClicked: confirm.showWithOptions({title: I18n.trFor("wellbeingInsights", "Combine these apps?"), message: I18n.trFor("wellbeingInsights", "Their past and future usage will appear under one name. You can unmerge them later."), confirmText: I18n.trFor("wellbeingInsights", "Combine"), onConfirm: () => root.confirmMerge()})
        }
        DButton { visible: root.mode === "preview" && !root.loading && !!root.controller?.errorMessage; variant: "text"; text: I18n.trFor("wellbeingInsights", "Retry preview"); enabled: !root.pendingAction; onClicked: root.requestPreview() }
    }
    Timer { id: searchDelay; interval: 150; onTriggered: if (root.mode === "catalog") root.refreshCatalog() }
}
