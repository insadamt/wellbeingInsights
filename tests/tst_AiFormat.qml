// AI Activity formatting: missing values stay distinct from zero, form input parses exactly, chart gaps survive,
// API cost keeps ranges and lower bounds, and bill VAT matches helper/ai_plans.py.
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

    function test_api_cost_keeps_zero_ranges_and_lower_bounds() {
        const money = cents => "$" + (cents / 100).toLocaleString(Qt.locale(), "f", 2);
        compare(Ai.apiCost(null), "");
        compare(Ai.apiCost({low_micros: null, high_micros: null, complete: false}), "", "nothing priced is not zero");
        compare(Ai.apiCost({low_micros: 0, high_micros: 0, complete: true}), money(0));
        compare(Ai.apiCost({low_micros: 4999, high_micros: 4999, complete: true}), "< $0.01");
        compare(Ai.apiCost({low_micros: 12345000, high_micros: 12349999, complete: true}), money(1235), "same cents: one value");
        compare(Ai.apiCost({low_micros: 21000000, high_micros: 25500000, complete: true}), money(2100) + "–" + money(2550));
        compare(Ai.apiCost({low_micros: 21000000, high_micros: 25500000, complete: false}), "≥ " + money(2100));
        compare(Ai.usdCents(5000), 1, "half a cent rounds up once");
    }

    function test_rates_read_like_the_pricing_pages() {
        compare(Ai.rate(15000000), "$15");
        compare(Ai.rate(300000), "$0.30");
        compare(Ai.rate(3750000), "$3.75");
        compare(Ai.rate(62500), "$0.0625");
        compare(Ai.rate(5000), "$0.005");
    }

    function test_vat_matches_the_helper() {
        compare(Ai.vat(2000, "", 2000), {base: 2000, tax: 0, total: 2000});
        compare(Ai.vat(2000, "added", 2000), {base: 2000, tax: 400, total: 2400});
        compare(Ai.vat(1999, "added", 2000), {base: 1999, tax: 400, total: 2399});
        compare(Ai.vat(3, "added", 2000), {base: 3, tax: 1, total: 4});
        compare(Ai.vat(2400, "included", 2000), {base: 2000, tax: 400, total: 2400});
        compare(Ai.vat(9, "included", 2000), {base: 7, tax: 2, total: 9});
    }

    function test_neutral_colours_differ_from_warning_colours() {
        verify(Ai.increaseColor(true) !== Ai.decreaseColor(true));
        verify(Ai.increaseColor(false) !== Ai.decreaseColor(false));
    }

    function test_billing_cycles_end_the_day_before_the_next_one() {
        compare(Ai.cycleEnd("2026-12-01", 1), "2026-12-31");
        compare(Ai.cycleEnd("2026-01-31", 1), "2026-02-27");
        compare(Ai.cycleEnd("2026-03-15", 1), "2026-04-14");
        compare(Ai.cycleEnd("2026-12-08", 12), "2027-12-07");
        compare(Ai.cycleEnd("2028-02-29", 12), "2029-02-27");
        compare(Ai.cycleEnd("nonsense", 1), "");
    }

    function test_month_bounds_and_day_counts() {
        compare(Ai.monthStart("2026-02-14"), "2026-02-01");
        compare(Ai.monthEnd("2026-02-14"), "2026-02-28");
        compare(Ai.monthEnd("2028-02-01"), "2028-02-29");
        compare(Ai.shiftDays("2026-03-01", -1), "2026-02-28");
        compare(Ai.dayCount("2026-12-01", "2026-12-31", "2026-12-08"), 31);
        compare(Ai.dayCount("2026-12-01", null, "2026-12-08"), 8);
        compare(Ai.dayCount("2026-12-08", "2026-12-08", "2026-12-08"), 1);
    }

    function test_readable_ranges() {
        const year = Ai.dateLabel("2026-12-31");
        verify(year.includes("2026"));
        verify(!Ai.dateLabel("2026-12-01", "2026-12-31").includes("2026"));
        compare(Ai.rangeLabel("2026-12-01", "2026-12-31", "ongoing"), Ai.dateLabel("2026-12-01", "2026-12-31") + " – " + year);
        compare(Ai.rangeLabel("2026-12-08", null, "ongoing"), Ai.dateLabel("2026-12-08") + " – ongoing");
        compare(Ai.rangeLabel("2026-12-08", "2026-12-08", "ongoing"), Ai.dateLabel("2026-12-08"));
        verify(Ai.rangeLabel("2026-12-20", "2027-01-19", "").split("2026").length === 2);
    }

    function test_cost_headline_names_bounds_and_ranges() {
        compare(Ai.costHeadline(null), {amount: "", kind: ""});
        compare(Ai.costHeadline({low_micros: 1500000, high_micros: 1500000, complete: true}).kind, "");
        const lower = Ai.costHeadline({low_micros: 143880000, high_micros: 150000000, complete: false});
        compare(lower.kind, "lower");
        verify(!lower.amount.startsWith("≥") && lower.amount.startsWith("$"));
        compare(Ai.costHeadline({low_micros: 1000000, high_micros: 2000000, complete: true}).kind, "range");
    }
}
