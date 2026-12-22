// Pure UI logic regression cases; depends on QtTest, no shell or compositor is started.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_19/Presentation.js" as Format

TestCase {
    name: "WellbeingFormat"

    function test_time_since_reads_as_people_say_it() {
        const now = new Date(2026, 11, 22, 14, 30), english = Qt.locale("en_US"), tr = text => text;
        compare(Format.since("", now, tr, english), "");
        compare(Format.since("invalid", now, tr, english), "");
        compare(Format.since(new Date(2026, 11, 22, 14, 29, 30).toISOString(), now, tr, english), "just now");
        compare(Format.since(new Date(2026, 11, 22, 14, 5).toISOString(), now, tr, english), "25 min ago");
        compare(Format.since(new Date(2026, 11, 22, 11, 0).toISOString(), now, tr, english), "3h ago");
        compare(Format.since(new Date(2026, 11, 21, 9, 5).toISOString(), now, tr, english), "yesterday 09:05");
        compare(Format.since(new Date(2026, 9, 3, 9, 5).toISOString(), now, tr, english), "3 Oct");
    }
    function test_fullPeriodDelta() {
        compare(Format.delta({seconds: -2700, percent: -75}), "−45m (−75.0%)");
        compare(Format.delta({seconds: 600, percent: null}), "+10m");
        compare(Format.delta({seconds: 3300, percent: 8.5}), "+55m (+8.5%)");
        compare(Format.delta({seconds: -28, percent: null}), "−28s");
        compare(Format.delta({seconds: null, percent: null}), "—");
    }

    function test_calendarNavigation() {
        compare(Format.shifted({kind: "month", anchor: "2024-03-31"}, -1).anchor, "2024-02-01");
        compare(Format.shifted({kind: "year", anchor: "2024-02-29"}, 1).anchor, "2025-01-01");
        compare(Format.shifted({kind: "week", anchor: "2026-11-15"}, -1).anchor, "2026-11-08");
        const range = Format.shifted({kind: "custom", start: "2026-11-01", end: "2026-11-10"}, -1);
        compare(range.start, "2026-10-22");
        compare(range.end, "2026-10-31");
    }

    function test_localDateAndDuration() {
        compare(Format.dateKey(new Date(2026, 10, 15, 23, 59)), "2026-11-15");
        compare(Format.duration(90061), "25h 1m");
    }

    function test_invalidDatesDoNotBecomeSelections() {
        verify(!Format.parseDate("2026-02-30"));
        verify(!Format.parseDate("2026-1-01"));
        verify(Format.parseDate("2024-02-29") !== null);
        verify(!Format.validSelection({kind: "day", anchor: "2026-11-16"}, "2026-11-15"));
        verify(!Format.validSelection({kind: "custom", start: "2026-11-12", end: "2026-11-01"}, "2026-11-15"));
        verify(Format.validSelection({kind: "custom", start: "2026-11-01", end: "2026-11-15"}, "2026-11-15"));
    }

    function test_periodLabelsRespectLocale() {
        compare(Format.periodLabel({start: "2026-11-01", end: "2026-11-30"}, "month", Qt.locale("en_US")), "November 2026");
        compare(Format.periodLabel({start: "2026-11-01", end: "2026-11-30"}, "month", Qt.locale("fr_FR")), "novembre 2026");
        compare(Format.periodLabel({start: "2026-01-01", end: "2026-12-31"}, "year", Qt.locale("en_US")), "2026");
    }

    function test_fullCalendarChartPreservesUsage() {
        const buckets = Format.chartBuckets({period: "month", current: {start: "2024-02-01", end: "2024-02-29"}, chart: [{date: "2024-02-02", seconds: 600, observed_days: 1}]});
        compare(buckets.length, 29);
        compare(buckets[1].seconds, 600);
        compare(buckets[28].date, "2024-02-29");
        compare(buckets[28].observed_days, 0);
    }
}
