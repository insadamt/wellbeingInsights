// Connection sessions of a period: how many, how long, how much, and the list by day. One day also shows on a clock.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "Comparison.js" as Comparison
import "NetworkFormatDecimal.js" as Bytes
import "Presentation.js" as Dates
import "Traffic.js" as Traffic

Column {
    id: root
    objectName: "networkHistoryView"
    property var report: null
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    readonly property var summary: report?.summary ?? ({})
    readonly property var changes: report?.comparisons ?? ({})
    // Sessions still running lead the first page only.
    readonly property var current: (report?.page ?? 0) === 0 ? report?.current_sessions ?? [] : []
    readonly property var sessions: report?.sessions ?? []
    readonly property bool severalInterfaces: new Set(current.concat(sessions).map(session => session.interface)).size > 1
    readonly property var days: {
        const all = current.concat(sessions), found = [];
        // One day is one list, also for a session that began the evening before.
        if (selection.kind === "day") return all.length ? [{day: report.current.start, sessions: all}] : [];
        for (const session of all) {
            const last = found[found.length - 1];
            if (last?.day === session.start_day) last.sessions.push(session);
            else found.push({day: session.start_day, sessions: [session]});
        }
        return found;
    }
    signal pageRequested(int page)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function clock(ms, day) {
        const time = new Date(ms), here = Dates.dateKey(time) === day;
        return (here ? "" : time.toLocaleDateString(Qt.locale(), "ddd") + " ") + Qt.formatTime(time, "HH:mm");
    }
    function lasting(delta) { return delta ? (delta.seconds > 0 ? "+" : "−") + Traffic.duration(Math.abs(delta.seconds)) : ""; }

    Headline {
        objectName: "networkHistorySummary"
        width: parent.width
        readonly property var traffic: Traffic.change(root.summary, root.changes.rx, root.changes.tx)
        label: Comparison.heading(text => root.tr(text), root.tr("Sessions"), root.selection, root.today, root.firstDay, Qt.locale())
        value: root.report ? String(root.summary.sessions ?? 0) : "—"
        number: root.summary.sessions ?? 0
        loading: root.report === null
        period: root.selection.kind
        basis: root.report?.comparison_basis ?? null
        delta: root.changes.sessions ?? null
        exact: root.changes.sessions ? (root.changes.sessions.seconds > 0 ? "+" : "−") + Math.abs(root.changes.sessions.seconds) : ""
        comparison: Comparison.phrase(text => root.tr(text), basis, root.selection.kind, root.changes.sessions ? String(root.summary.sessions - root.changes.sessions.seconds) : "")
        stats: [
            {label: root.tr("Average"), value: Traffic.duration(root.summary.average_ms), delta: root.changes.average_ms ?? null, exact: root.lasting(root.changes.average_ms)},
            {label: root.tr("Longest"), value: Traffic.duration(root.summary.longest_ms), delta: root.changes.longest_ms ?? null, exact: root.lasting(root.changes.longest_ms)},
            {label: root.tr("Data"), value: Bytes.bytes(Traffic.of(root.summary)), delta: traffic, exact: Bytes.change(traffic)}
        ]
    }
    Column {
        width: parent.width
        visible: root.selection.kind === "day" && root.current.length + root.sessions.length > 0
        spacing: Theme.spacingM
        SectionTitle { width: parent.width; title: root.tr("When") }
        SessionTimeline { width: parent.width; day: root.report?.current?.start ?? ""; sessions: root.current.concat(root.sessions) }
    }
    Column {
        width: parent.width
        visible: root.report !== null
        spacing: Theme.spacingM
        SectionTitle {
            width: parent.width
            title: root.tr("Sessions")
            note: root.tr("A break of up to two minutes on the same network does not end a session.")
            Pager { page: root.report?.page ?? 0; pageSize: root.report?.page_size ?? 30; total: root.report?.timeline_count ?? 0; ahead: root.report?.current_sessions?.length ?? 0; onRequested: page => root.pageRequested(page) }
        }
        Repeater {
            model: root.days
            Column {
                id: group
                required property var modelData
                required property int index
                width: root.width
                spacing: Theme.spacingXS
                Caption { anchors.left: parent.left; visible: root.selection.kind !== "day"; text: Dates.parseDate(group.modelData.day)?.toLocaleDateString(Qt.locale(), "dddd, d MMMM") ?? ""; color: Theme.surfaceText; font.weight: Theme.fontWeightMedium }
                DataTable {
                    width: parent.width
                    headed: group.index === 0
                    columns: [{label: root.tr("Network"), sortable: false}, {label: root.tr("From – to"), width: 10, priority: 0, sortable: false}, {label: root.tr("Duration"), width: 5.5, priority: 1, sortable: false}, {label: root.tr("Received"), width: 5.5, priority: 2, sortable: false}, {label: root.tr("Sent"), width: 5.5, priority: 3, sortable: false}].concat(root.severalInterfaces ? [{label: root.tr("Interface"), width: 6, priority: 4, sortable: false}] : [])
                    rows: group.modelData.sessions.map(session => ({id: session.id, objectName: "networkHistorySession", icon: "wifi", live: !session.ended,
                        cells: [session.name, root.clock(session.start_ms, group.modelData.day) + " – " + (session.ended ? root.clock(session.last_ms, group.modelData.day) : root.tr("now")), Traffic.duration(session.duration_ms), Bytes.bytes(session.rx), Bytes.bytes(session.tx), session.interface]}))
                }
            }
        }
        EmptyState { width: parent.width; visible: root.days.length === 0; iconName: "wifi_off"; text: root.tr("No Wi-Fi session in this period") }
    }
}
