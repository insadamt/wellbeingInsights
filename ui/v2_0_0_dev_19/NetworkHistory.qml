// A period summary and a day-grouped timeline of observed Wi-Fi sessions.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format

Column {
    id: root
    property var report: null
    property string period: "day"
    property string sortBy: "recent"
    property string expanded: ""
    readonly property var summary: report?.summary ?? {}
    readonly property var timeline: report?.sessions ?? []
    readonly property var current: report?.current_sessions ?? []
    signal sortRequested(string sort)
    signal pageRequested(int page)
    spacing: Theme.spacingM

    function tr(label) { return I18n.trFor("wellbeingInsights", label); }
    function duration(ms) {
        if (ms == null) return "—";
        const s = Math.round(ms / 1000);
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        return [h ? h + "h" : "", m ? m + "m" : "", s % 60 && !h ? s % 60 + "s" : ""].filter(Boolean).join(" ") || "0s";
    }
    function clock(ms) { return Qt.formatTime(new Date(ms), "HH:mm"); }
    function dayLabel(key) {
        const pieces = key.split("-").map(Number);
        return Qt.formatDate(new Date(pieces[0], pieces[1] - 1, pieces[2]), "dddd, d MMMM");
    }

    component Stat: MetricTile {
        required property string field
        grouped: true
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignTop
        value: field === "sessions" ? String(root.summary[field] ?? "—")
            : (field === "rx" || field === "tx") ? Format.bytes(root.summary[field]) : root.duration(root.summary[field])
        period: root.period
        delta: root.report?.comparisons?.[field] ?? null
        omitComparison: root.period === "all" || root.report == null
        neutralDelta: true
        missingComparisonText: root.tr("No baseline")
        changeText: {
            if (!delta) return "";
            if (field === "rx" || field === "tx") return Format.change(delta);
            const sign = delta.seconds > 0 ? "+" : delta.seconds < 0 ? "−" : "";
            return sign + (field === "sessions" ? Math.abs(delta.seconds).toString() : root.duration(Math.abs(delta.seconds)));
        }
    }

    Rectangle {
        id: summaryPanel
        objectName: "networkHistorySummary"
        width: parent.width
        height: summaryBody.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)

        ColumnLayout {
            id: summaryBody
            x: Theme.spacingM
            y: Theme.spacingM
            width: Math.max(0, parent.width - x * 2)
            spacing: Theme.spacingM
            GridLayout {
                Layout.fillWidth: true
                columns: width < 330 ? 2 : 3
                columnSpacing: Theme.spacingM
                rowSpacing: Theme.spacingM
                Stat { field: "sessions"; label: root.tr("Sessions"); iconName: "wifi" }
                Stat { field: "average_ms"; label: root.tr("Average session"); iconName: "schedule" }
                Stat { field: "longest_ms"; label: root.tr("Longest session"); iconName: "timer" }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Theme.outlineWidth
                color: Theme.withAlpha(Theme.outline, 0.28)
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingM
                Stat { field: "rx"; label: root.tr("Received"); iconName: "download"; prominent: true }
                Stat { field: "tx"; label: root.tr("Sent"); iconName: "upload"; prominent: true }
            }
        }
    }

    component SessionCard: Rectangle {
        id: card
        required property var entry
        property bool currentSession: false
        readonly property bool expanded: !currentSession && root.expanded === String(entry.id)
        width: parent.width
        height: body.implicitHeight + Theme.spacingS * 2
        radius: Theme.cornerRadius
        color: currentSession ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh

        DListItem {
            objectName: "networkHistorySessionAction"
            anchors.fill: parent
            z: 0
            visible: !card.currentSession
            isSelected: card.expanded
            Accessible.role: Accessible.Button
            Accessible.name: card.entry.name + ", " + root.clock(card.entry.start_ms) + ", " + root.duration(card.entry.duration_ms)
            onClicked: root.expanded = card.expanded ? "" : String(card.entry.id)
        }
        ColumnLayout {
            id: body
            x: Theme.spacingM
            y: Theme.spacingS
            width: Math.max(0, parent.width - x * 2)
            spacing: Theme.spacingS
            RowLayout {
                Layout.fillWidth: true
                Layout.minimumHeight: 44
                spacing: Theme.spacingS
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: Math.min(9, Theme.cornerRadius)
                    color: Theme.withAlpha(Theme.surfaceText, 0.09)
                    DIcon { anchors.centerIn: parent; name: "wifi"; size: Theme.iconSizeMedium; color: Theme.surfaceText }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 3
                    StyledText {
                        Layout.fillWidth: true
                        text: card.entry.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: card.currentSession ? "● " + root.tr("Connected") + " · " + card.entry.interface
                            : root.clock(card.entry.start_ms) + " – " + root.clock(card.entry.last_ms)
                        textFormat: Text.PlainText
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }
                ColumnLayout {
                    Layout.maximumWidth: Math.max(58, body.width * 0.47)
                    spacing: 3
                    StyledText {
                        Layout.fillWidth: true
                        text: root.duration(card.entry.duration_ms)
                        font.pixelSize: card.currentSession ? Theme.fontSizeLarge : Theme.fontSizeMedium
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: card.currentSession ? root.tr("Observed from") + " " + root.clock(card.entry.start_ms)
                            : Format.pair(card.entry.rx, card.entry.tx)
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                        horizontalAlignment: Text.AlignRight
                        wrapMode: Text.WordWrap
                    }
                }
                DIcon {
                    visible: !card.currentSession
                    name: card.expanded ? "expand_less" : "chevron_right"
                    size: Theme.iconSizeSmall
                    color: Theme.surfaceVariantText
                }
            }
            Rectangle {
                Layout.fillWidth: true
                visible: card.currentSession || card.expanded
                implicitHeight: Theme.outlineWidth
                color: Theme.withAlpha(Theme.outline, 0.25)
            }
            RowLayout {
                Layout.fillWidth: true
                visible: card.currentSession
                StyledText { Layout.fillWidth: true; text: "↓  " + Format.bytes(card.entry.rx); Accessible.name: root.tr("Received") + " " + Format.bytes(card.entry.rx) }
                StyledText { Layout.fillWidth: true; text: "↑  " + Format.bytes(card.entry.tx); Accessible.name: root.tr("Sent") + " " + Format.bytes(card.entry.tx) }
            }
            StyledText {
                visible: card.expanded
                Layout.fillWidth: true
                objectName: "networkHistorySessionDetails"
                text: card.entry.interface + "\n" + root.tr("First seen") + ": " + Format.timestamp(card.entry.start_ms)
                    + "\n" + root.tr("Last seen") + ": " + Format.timestamp(card.entry.last_ms)
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
        }
    }

    Column {
        width: parent.width
        spacing: Theme.spacingS
        visible: root.current.length > 0
        StyledText { text: root.tr(root.current.length === 1 ? "Current session" : "Current sessions"); font.weight: Theme.fontWeightMedium }
        Repeater {
            model: root.current
            SessionCard { required property var modelData; entry: modelData; currentSession: true }
        }
    }

    RowLayout {
        width: parent.width
        StyledText { Layout.fillWidth: true; text: root.tr("Sessions"); font.weight: Theme.fontWeightMedium }
        DDropdown {
            objectName: "networkHistorySort"
            Accessible.name: root.tr("Sort sessions")
            text: ""
            dropdownWidth: Math.min(155, root.width * 0.52)
            Layout.preferredWidth: dropdownWidth
            optionValues: ["recent", "oldest", "duration"]
            options: ["Most recent", "Oldest first", "Longest per day"].map(label => root.tr(label))
            currentValue: root.sortBy
            onValueChanged: value => root.sortRequested(value)
        }
    }

    StyledText {
        visible: root.report != null && !root.timeline.length
        text: root.tr(root.current.length ? "No completed sessions in this period" : "No sessions in this period")
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.surfaceVariantText
    }
    Column {
        width: parent.width
        spacing: Theme.spacingS
        Repeater {
            model: root.timeline
            delegate: Column {
                id: timelineEntry
                required property int index
                required property var modelData
                readonly property bool newDay: index === 0 || root.timeline[index - 1]?.start_day !== modelData.start_day
                readonly property bool lastOfDay: index >= root.timeline.length - 1 || root.timeline[index + 1]?.start_day !== modelData.start_day
                width: parent.width
                spacing: Theme.spacingXS
                StyledText {
                    visible: timelineEntry.newDay
                    text: root.dayLabel(timelineEntry.modelData.start_day)
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
                Item {
                    width: parent.width
                    height: session.height
                    Rectangle {
                        x: Theme.spacingXS
                        y: 12
                        width: 1
                        height: timelineEntry.lastOfDay ? 0 : parent.height + Theme.spacingS - y
                        color: Theme.withAlpha(Theme.outline, 0.35)
                    }
                    Rectangle {
                        x: Theme.spacingXS - 2
                        y: 11
                        width: 5; height: width; radius: width / 2
                        color: Theme.surfaceVariantText
                    }
                    SessionCard {
                        id: session
                        objectName: "networkHistorySession"
                        x: Theme.spacingM
                        width: Math.max(0, parent.width - x)
                        entry: timelineEntry.modelData
                    }
                }
            }
        }
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingS
        visible: (root.report?.timeline_count ?? 0) > (root.report?.page_size ?? 30)
        DButton {
            text: root.tr("Previous page")
            iconName: "navigate_before"
            variant: "text"
            enabled: (root.report?.page ?? 0) > 0
            onClicked: root.pageRequested(root.report.page - 1)
        }
        DButton {
            text: root.tr("Next page")
            iconName: "navigate_next"
            variant: "text"
            enabled: ((root.report?.page ?? 0) + 1) * (root.report?.page_size ?? 30) < (root.report?.timeline_count ?? 0)
            onClicked: root.pageRequested(root.report.page + 1)
        }
    }
}
