// Current Wi-Fi connection, searchable usage-ranked networks, and reversible grouping.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format

Column {
    id: root
    objectName: "networkConnectionsView"
    property var report: null
    property string groupId: ""
    property bool editing: false
    property bool busy: false
    property bool externalBack: false
    readonly property string backDestination: editing ? tr("Cancel group editing") : groupId ? tr("Back to Connections") : ""
    property string actionError: ""
    property string query: ""
    property string sortBy: "rx"
    property string period: "day"
    readonly property string metric: sortBy === "tx" ? "tx" : "rx"
    readonly property var allNetworks: report?.networks ?? []
    readonly property var currentGroup: report?.groups?.find(group => group.id === groupId) ?? null
    readonly property var connected: allNetworks.filter(network => network.connected)
    readonly property bool canCreate: !busy && allNetworks.filter(network => !network.group_id).length >= 2
    readonly property var source: currentGroup ? currentGroup.members : (report?.groups ?? []).concat(allNetworks.filter(network => !network.group_id))
    readonly property real total: source.reduce((sum, entry) => sum + (entry[metric] ?? 0), 0)
    readonly property var entries: source.filter(entry => matches(entry, query)).sort((a, b) =>
        (sortBy === "name" ? 0 : (b[metric] ?? -1) - (a[metric] ?? -1)) || a.name.localeCompare(b.name))
    signal historyRequested(string type, string identifier)
    signal saveRequested(var draft)
    signal removeRequested(string groupId)
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function matches(entry, search) {
        const terms = search.trim().toLowerCase().split(/\s+/).filter(Boolean);
        const text = [entry.name].concat((entry.members ?? []).map(member => member.name)).join(" ").toLowerCase();
        return terms.every(term => text.includes(term));
    }
    function handleEscape() {
        if (busy) return true;
        if (editing) { editing = false; return true; }
        if (groupId) { groupId = ""; return true; }
        return false;
    }
    function beginEdit() {
        if (busy || (!currentGroup && !canCreate)) return;
        editing = true;
        editor.item?.focusName();
    }

    Loader {
        id: editor
        width: parent.width
        active: root.editing
        visible: active
        onLoaded: item.focusName()
        sourceComponent: NetworkGroupEditor {
            group: root.currentGroup
            networks: root.allNetworks
            icons: root.report?.icons ?? []
            busy: root.busy
            error: root.actionError
            onAccepted: draft => root.saveRequested(draft)
            onCancelled: root.editing = false
            onRemoveRequested: identifier => root.removeRequested(identifier)
        }
    }

    Column {
        id: list
        width: parent.width
        visible: !root.editing
        spacing: Theme.spacingM

        Flow {
            width: parent.width
            spacing: Theme.spacingS
            visible: root.currentGroup !== null
            ActivityBackButton {
                visible: !root.externalBack
                destinationLabel: root.tr("Back to Connections")
                onClicked: root.groupId = ""
            }
            DButton {
                text: root.tr("Edit group")
                iconName: "edit"
                variant: "tonal"
                buttonHeight: Theme.buttonHeightXS
                onClicked: root.beginEdit()
            }
            DButton {
                text: root.tr("View history")
                iconName: "history"
                variant: "text"
                buttonHeight: Theme.buttonHeightXS
                onClicked: root.historyRequested("group", root.groupId)
            }
        }

        Repeater {
            model: root.currentGroup ? [root.currentGroup] : root.connected
            DCard {
                id: summary
                objectName: "networkCurrentConnection"
                required property var modelData
                width: list.width
                implicitHeight: content.implicitHeight + pad * 2
                color: Theme.surfaceContainerHigh
                border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
                Accessible.name: modelData.name + ", " + Format.pair(modelData.rx, modelData.tx)
                Column {
                    id: content
                    width: parent.width
                    spacing: Theme.spacingM
                    RowLayout {
                        width: parent.width
                        spacing: Theme.spacingM
                        Rectangle {
                            Layout.preferredWidth: 49
                            Layout.preferredHeight: 49
                            radius: Math.min(Theme.cornerRadius, 12)
                            color: Theme.withAlpha(Theme.surfaceText, 0.10)
                            DIcon { anchors.centerIn: parent; size: Theme.iconSizeMedium; name: summary.modelData.icon; color: Theme.surfaceText }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: Theme.spacingXS
                            StyledText {
                                Layout.fillWidth: true
                                text: summary.modelData.type === "group" ? root.tr("%1 networks").arg(summary.modelData.members?.length ?? 0) : root.tr("Current connection")
                                color: Theme.surfaceVariantText
                                elide: Text.ElideRight
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: summary.modelData.name
                                textFormat: Text.PlainText
                                horizontalAlignment: Text.AlignLeft
                                font.pixelSize: Theme.fontSizeLarge + 3
                                elide: Text.ElideRight
                            }
                        }
                        StyledText {
                            visible: summary.modelData.connected === true
                            text: "● " + root.tr("Connected")
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                    Rectangle { width: parent.width; height: Theme.outlineWidth; color: summary.border.color }
                    Row {
                        id: totals
                        width: parent.width
                        spacing: Theme.spacingM
                        Repeater {
                            model: [{amount: summary.modelData.rx, delta: summary.modelData.delta_rx, label: "↓  " + root.tr("Received")},
                                    {amount: summary.modelData.tx, delta: summary.modelData.delta_tx, label: "↑  " + root.tr("Sent")}]
                            Column {
                                id: traffic
                                required property var modelData
                                width: (totals.width - totals.spacing) / 2
                                spacing: Theme.spacingS
                                StyledText {
                                    width: parent.width
                                    text: Format.bytes(traffic.modelData.amount)
                                    font.pixelSize: Theme.fontSizeDisplay
                                    minimumPixelSize: Theme.fontSizeMedium
                                    fontSizeMode: Text.HorizontalFit
                                    elide: Text.ElideRight
                                }
                                StyledText { width: parent.width; text: traffic.modelData.label; color: Theme.surfaceVariantText; elide: Text.ElideRight }
                                DeltaBadge {
                                    width: Math.min(singleLineWidth, traffic.width)
                                    visible: root.period !== "all" && traffic.modelData.amount != null
                                    delta: traffic.modelData.delta ?? null
                                    changeText: Format.change(delta)
                                    period: root.period
                                    missingComparisonText: root.tr("No baseline")
                                    increaseColor: Theme.primary
                                    decreaseColor: Theme.primary
                                }
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            width: parent.width
            spacing: Theme.spacingS
            AppSearchField {
                id: searchBox
                objectName: "networkConnectionSearch"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                outlined: true
                placeholderText: root.tr("Search networks")
                onTextChanged: root.query = text
            }
            DDropdown {
                objectName: "networkConnectionSort"
                Accessible.name: root.tr("Sort networks")
                text: ""
                dropdownWidth: Math.min(138, list.width * 0.42)
                Layout.preferredWidth: dropdownWidth
                options: [root.tr("Received"), root.tr("Sent"), root.tr("Name")]
                optionValues: ["rx", "tx", "name"]
                currentValue: root.sortBy
                onValueChanged: value => root.sortBy = value
            }
        }
        RowLayout {
            width: parent.width
            StyledText { Layout.fillWidth: true; text: root.tr("Networks"); font.weight: Theme.fontWeightMedium }
            StyledText { text: String(root.entries.length); color: Theme.surfaceVariantText }
        }
        Repeater {
            model: root.entries
            ConnectionCard {
                required property var modelData
                width: list.width
                entry: modelData
                metric: root.metric
                total: root.total
                period: root.period
                onClicked: {
                    if (entry.type === "group") {
                        if (root.query) searchBox.clear();
                        root.groupId = entry.id;
                    } else root.historyRequested("network", entry.id);
                }
            }
        }
        StyledText {
            width: parent.width
            visible: root.entries.length === 0
            text: root.source.length ? root.tr("No networks match your search") : root.report ? root.tr("No Wi-Fi connections observed") : root.tr("Loading connections…")
            color: Theme.surfaceVariantText
            wrapMode: Text.WordWrap
        }
    }

    component ConnectionCard: DCard {
        id: root
        objectName: "networkConnectionCard"
        required property var entry
        required property string metric
        required property var total
        required property string period
        readonly property real fraction: total > 0 && entry[metric] != null ? entry[metric] / total : 0
        readonly property string share: total > 0 && entry[metric] != null ? (fraction * 100).toLocaleString(Qt.locale(), "f", 1) + "%" : "—"
        color: Theme.surfaceContainerHigh
        border.width: 0
        implicitHeight: body.implicitHeight + pad * 2
        clickable: true
        Accessible.role: Accessible.Button
        Accessible.name: entry.name + ", " + Format.pair(entry.rx, entry.tx)
        Accessible.description: (entry.connected ? I18n.trFor("wellbeingInsights", "Connected") + ". " : "")
            + (metric === "tx" ? I18n.trFor("wellbeingInsights", "Sent") : I18n.trFor("wellbeingInsights", "Received")) + ": " + share
        RowLayout {
            id: body
            width: parent.width
            spacing: Theme.spacingS
            Rectangle {
                Layout.preferredWidth: body.width >= 400 ? 43 : 34
                Layout.preferredHeight: width
                radius: Math.min(Theme.cornerRadius, 9)
                color: Theme.withAlpha(Theme.surfaceText, 0.09)
                DIcon { anchors.centerIn: parent; name: root.entry.icon; size: Theme.iconSizeMedium; color: Theme.surfaceText }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Theme.spacingS
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXS
                    Rectangle {
                        visible: root.entry.connected === true
                        Layout.preferredWidth: 7
                        Layout.preferredHeight: 7
                        radius: 3.5
                        color: Theme.surfaceText
                    }
                    StyledText {
                        objectName: "networkConnectionName"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: root.entry.name
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideRight
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingS
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 3
                        radius: 2
                        color: Theme.withAlpha(Theme.surfaceText, 0.16)
                        Rectangle { width: parent.width * root.fraction; height: parent.height; radius: 2; color: Theme.surfaceText }
                    }
                    StyledText { visible: root.share !== "—"; text: root.share; color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
                }
            }
            Column {
                id: rowAmounts
                readonly property real naturalNumberWidth: Math.max(rxLine.numberWidth, txLine.numberWidth)
                readonly property real naturalBadgeWidth: Math.max(rxLine.badgeWidth, txLine.badgeWidth)
                readonly property real numberColumn: Math.min(naturalNumberWidth, width)
                Layout.preferredWidth: Math.min(Math.max(0, body.width - 76), body.width * 0.57,
                    naturalNumberWidth + (naturalBadgeWidth > 0 ? Theme.spacingS + naturalBadgeWidth : 0))
                spacing: Theme.spacingXS
                TrafficLine {
                    id: rxLine
                    width: rowAmounts.width
                    numberColumn: rowAmounts.numberColumn
                    direction: "rx"
                    entry: root.entry
                    activeMetric: root.metric
                    period: root.period
                }
                TrafficLine {
                    id: txLine
                    width: rowAmounts.width
                    numberColumn: rowAmounts.numberColumn
                    direction: "tx"
                    entry: root.entry
                    activeMetric: root.metric
                    period: root.period
                }
            }
            DIcon {
                visible: body.width >= 270
                name: I18n.isRtl ? "chevron_left" : "chevron_right"
                size: Theme.iconSizeSmall
                color: Theme.surfaceVariantText
            }
        }
    }
    component TrafficLine: Row {
        id: line
        objectName: "networkConnectionTrafficLine"
        required property string direction
        required property var entry
        required property string period
        required property string activeMetric
        required property real numberColumn
        readonly property real numberWidth: amount.implicitWidth
        readonly property real badgeWidth: showComparison ? badge.singleLineWidth : 0
        readonly property bool showComparison: period !== "all" && entry[direction] != null
        spacing: Theme.spacingS
        clip: true
        StyledText {
            id: amount
            objectName: "networkConnectionTrafficValue"
            anchors.verticalCenter: line.verticalCenter
            width: line.numberColumn
            text: (line.direction === "rx" ? "↓ " : "↑ ") + Format.bytes(line.entry[line.direction])
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            font.pixelSize: Theme.fontSizeSmall
            color: line.activeMetric === line.direction ? Theme.surfaceText : Theme.surfaceVariantText
        }
        DeltaBadge {
            id: badge
            anchors.verticalCenter: line.verticalCenter
            visible: line.showComparison && width > 0
            width: Math.max(0, Math.min(singleLineWidth, line.width - line.numberColumn - line.spacing))
            delta: line.entry["delta_" + line.direction] ?? null
            changeText: Format.change(delta)
            period: line.period
            missingComparisonText: I18n.trFor("wellbeingInsights", "No baseline")
            increaseColor: Theme.primary
            decreaseColor: Theme.primary
        }
    }

}
