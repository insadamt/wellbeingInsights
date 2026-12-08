// AI Activity formatting: missing values stay distinct from zero, form input parses exactly, chart gaps survive.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_19/AiFormat.js" as Ai

TestCase {
    name: "AiFormat"

    function test_missing_values_are_not_zero() {
        compare(Ai.count(null), "—");
        compare(Ai.tokens(undefined), "—");
        compare(Ai.count(0), Number(0).toLocaleString(Qt.locale(), "f", 0));
        compare(Ai.change(null), "");
    }

    function test_token_totals_are_compact() {
        compare(Ai.tokens(950), Number(950).toLocaleString(Qt.locale(), "f", 0));
        verify(Ai.tokens(6519724426).endsWith("B"));
        verify(Ai.tokens(108500000).endsWith("M"));
        verify(Ai.tokens(-2500000).startsWith("−"));
    }

    function test_amounts_parse_to_exact_cents() {
        compare(Ai.cents("20,50"), 2050);
        compare(Ai.cents("20.5"), 2050);
        compare(Ai.cents(" 7 "), 700);
        compare(Ai.cents("0.07"), 7);
        for (const invalid of ["", "-1", "1.234", "1e3", "abc", "12,5,0"])
            compare(Ai.cents(invalid), -1, invalid);
    }

    function test_dates_must_be_real_calendar_days() {
        verify(Ai.validDate("2026-02-28"));
        verify(!Ai.validDate("2026-02-30"));
        verify(!Ai.validDate("2026-2-3"));
        verify(!Ai.validDate(""));
    }

    function test_chart_buckets_keep_gaps_and_hourly_days() {
        const buckets = Ai.chartBuckets([
            {date: "2026-12-08T05:00", label: "05:00", responses: 3},
            {date: "2026-12-08T23:00", label: "23:00", responses: null},
            {date: "2026-05", label: "", responses: 0}
        ], "responses");
        compare(buckets[0].seconds, 3);
        compare(buckets[0].observed_days, 1);
        compare(buckets[0].day, "2026-12-08");
        compare(buckets[1].observed_days, 0, "unknown hours are gaps, not zero");
        compare(buckets[2].observed_days, 1, "a recorded zero is a point");
        compare(buckets[2].day, "2026-05-01");
    }

    function test_neutral_colours_differ_from_warning_colours() {
        verify(Ai.increaseColor(true) !== Ai.decreaseColor(true));
        verify(Ai.increaseColor(false) !== Ai.decreaseColor(false));
    }
}
