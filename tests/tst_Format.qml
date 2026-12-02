// Pure UI logic regression cases; depends on QtTest, no shell or compositor is started.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_12/Presentation.js" as Format

TestCase {
    name: "WellbeingFormat"

    function test_syncTimestampHasLocalDateAndTime() {
        compare(Format.syncLabel("", Qt.locale("en_US")), "—");
        compare(Format.syncLabel("invalid", Qt.locale("en_US")), "—");
        const label = Format.syncLabel("2026-11-16T12:34:56+00:00", Qt.locale("en_US"));
        verify(label.includes("2026"));
        verify(label.includes(":"));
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

    function test_chartFitsMonthButScrollsLongHistory() {
        const month = Format.chartGeometry(31, 320, false, 48, 8);
        fuzzyCompare(month.width, 320, 0.001);
        verify(month.bar > 0 && month.bar < month.slot);
        const longRange = Format.chartGeometry(120, 320, true, 48, 8);
        compare(longRange.width, 5760);
        compare(Format.bucketSelection({date: "2026-11"}).anchor, "2026-11-01");
        compare(Format.bucketSelection({date: "2026-11-15"}).kind, "day");
    }

    function test_fullCalendarChartPreservesUsage() {
        const buckets = Format.chartBuckets({period: "month", current: {start: "2024-02-01", end: "2024-02-29"}, chart: [{date: "2024-02-02", seconds: 600, observed_days: 1}]});
        compare(buckets.length, 29);
        compare(buckets[1].seconds, 600);
        compare(buckets[28].date, "2024-02-29");
        compare(buckets[28].observed_days, 0);
    }
}
