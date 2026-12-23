// AI Activity formatting: missing values stay distinct from zero, form input parses exactly, chart gaps survive,
// API cost keeps ranges and small amounts, and bill VAT matches helper/ai_plans.py.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_41/AiFormat.js" as Ai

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

    function test_worth_only_weighs_bills_of_recorded_days() {
        const usage = {cost: {low_micros: 30000000}}, bill = (cents, currency, recorded) => ({amount_cents: cents, currency: currency, usage: recorded ? usage : null});
        compare(Ai.valueShare({usage: usage, bills: [bill(1000, "USD", true)]}), 3);
        compare(Ai.valueShare({usage: usage, bills: [bill(1000, "USD", true), bill(4000, "USD", false)]}), 3, "a bill from before the logs says nothing");
        compare(Ai.valueShare({usage: usage, bills: [bill(1000, "USD", true), bill(1000, "EUR", true)]}), null, "currencies are never mixed");
        compare(Ai.valueShare({usage: usage, bills: [bill(4000, "USD", false)]}), null);
        compare(Ai.valueShare({usage: {cost: {low_micros: null}}, bills: [bill(1000, "USD", true)]}), null);
        const amount = (value) => Number(value).toLocaleString(Qt.locale(), "f", 2);
        compare(Ai.billed([bill(1000, "USD", true), bill(2050, "EUR", true), bill(500, "USD", false)]), amount(20.5) + " EUR · $" + amount(15));
        compare(Ai.billed([]), "");
    }

    function test_dates_must_be_real_calendar_days() {
        verify(Ai.validDate("2026-02-28"));
        verify(!Ai.validDate("2026-02-30"));
        verify(!Ai.validDate("2026-2-3"));
        verify(!Ai.validDate(""));
    }

    function test_api_cost_keeps_zero_and_ranges_and_has_no_sign() {
        const money = cents => "$" + (cents / 100).toLocaleString(Qt.locale(), "f", 2);
        compare(Ai.apiCost(null), "");
        compare(Ai.apiCost({low_micros: null, high_micros: null, complete: false}), "", "nothing priced is not zero");
        compare(Ai.apiCost({low_micros: 0, high_micros: 0, complete: true}), money(0));
        const small = (value, digits) => "$" + value.toLocaleString(Qt.locale(), "f", digits);
        compare([4, 4999, 9400, 9600, 10000].map(Ai.usd), [small(0.000004, 6), small(0.005, 3), small(0.009, 3), money(1), money(1)], "less than a cent keeps its first digit");
        compare(Ai.apiCost({low_micros: 1200, high_micros: 3800, complete: true}), small(0.001, 3) + "–" + small(0.004, 3));
        compare(Ai.apiCost({low_micros: 12345000, high_micros: 12349999, complete: true}), money(1235), "same cents: one value");
        compare(Ai.apiCost({low_micros: 21000000, high_micros: 25500000, complete: true}), money(2100) + "–" + money(2550));
        compare(Ai.apiCost({low_micros: 21000000, high_micros: 25500000, complete: false}), money(2100) + "–" + money(2550), "an incomplete estimate shows its range too");
        compare(Ai.apiCost({low_micros: 12340000, high_micros: 12340000, complete: false}), money(1234));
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

    function test_billing_cycles_end_the_day_before_the_next_one() {
        compare(Ai.cycleEnd("2026-12-01", 1), "2026-12-31");
        compare(Ai.cycleEnd("2026-01-31", 1), "2026-02-27");
        compare(Ai.cycleEnd("2026-03-15", 1), "2026-04-14");
        compare(Ai.cycleEnd("2026-12-08", 12), "2027-12-07");
        compare(Ai.cycleEnd("2028-02-29", 12), "2029-02-27");
        compare(Ai.cycleEnd("nonsense", 1), "");
    }

    function test_day_counts() {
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

    function test_cost_cells_stay_short() {
        compare(Ai.costCell(null), "—");
        compare(Ai.costCell({low_micros: null, high_micros: null, complete: false}), "—", "nothing priced is not zero");
        compare(Ai.costCell({low_micros: 1979770000, high_micros: 2475100000, complete: true}), "$" + Number(1980).toLocaleString(Qt.locale(), "f", 0) + "–" + Number(2475).toLocaleString(Qt.locale(), "f", 0));
        compare(Ai.costCell({low_micros: 12340000, high_micros: 12340000, complete: false}), Ai.usd(12340000), "what is not priced is in the note, not in a sign");
        compare(Ai.costCell({low_micros: 360000, high_micros: 360000, complete: true}), Ai.usd(360000));
    }

    function test_a_tiny_share_is_not_zero() {
        const share = (value, digits) => value.toLocaleString(Qt.locale(), "f", digits) + "%";
        compare([0, 0.0000032, 0.0003, 0.00096, 0.0123, 0.0996, 0.47, 1].map(Ai.percent), ["0%", share(0.0003, 4), share(0.03, 2), share(0.1, 1), share(1.2, 1), share(10, 1), "47%", "100%"]);
    }
}
