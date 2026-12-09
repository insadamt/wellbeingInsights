// A period summary and a day-grouped timeline of observed Wi-Fi sessions.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format
import "Comparison.js" as Comparison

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

    function display(field) {
        return field === "sessions" ? String(summary[field] ?? "—")
            : (field === "rx" || field === "tx") ? Format.bytes(summary[field]) : duration(summary[field]);
    }
    function changeText(field, delta) {
        if (!delta) return "";
        if (field === "rx" || field === "tx") return Format.change(delta);
        const sign = delta.seconds > 0 ? "+" : delta.seconds < 0 ? "−" : "";
        return sign + (field === "sessions" ? Math.abs(delta.seconds).toString() : duration(Math.abs(delta.seconds)));
    }
    readonly property var dataDelta: {
        const rx = report?.comparisons?.rx?.seconds, tx = report?.comparisons?.tx?.seconds;
        if (rx == null || tx == null) return null;
        const now = (summary.rx ?? 0) + (summary.tx ?? 0), before = now - rx - tx;
        return {seconds: rx + tx, percent: before > 0 ? (rx + tx) / before * 100 : null};
    }

    SummaryBand {
        objectName: "networkHistorySummary"
        width: parent.width
        metric: "network"
        period: root.period
        basis: root.report?.comparison_basis ?? null
        leadLabel: root.tr("Data used")
        leadIcon: "swap_vert"
        leadValue: root.summary.rx == null && root.summary.tx == null ? "—" : Format.bytes((root.summary.rx ?? 0) + (root.summary.tx ?? 0))
        leadDelta: root.dataDelta
        leadChangeText: root.dataDelta ? Format.change(root.dataDelta) : ""
        comparisonText: root.dataDelta ? Comparison.phrase(text => root.tr(text), basis, root.period,
            Format.bytes((root.summary.rx ?? 0) + (root.summary.tx ?? 0) - root.dataDelta.seconds)) : ""
        trend: (root.report?.trend ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed,
            value: (entry.values?.rx ?? 0) + (entry.values?.tx ?? 0)}))
        formatTrendValue: value => Format.bytes(value)
        metrics: [["sessions", "Sessions"], ["average_ms", "Average session"], ["longest_ms", "Longest session"], ["rx", "Received"], ["tx", "Sent"]]
            .map(([field, label]) => ({label: root.tr(label), value: root.display(field),
                delta: root.report?.comparisons?.[field] ?? null, changeText: root.changeText(field, root.report?.comparisons?.[field] ?? null)}))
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
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        horizontalAlignment: Text.AlignRight
                        wrapMode: Text.WordWrap
                    }
                }
                DIcon {
                    visible: !card.currentSession
                    name: card.expanded ? "expand_less" : "chevron_right"
                    size: Theme.iconSizeSmall
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
