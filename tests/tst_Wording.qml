// Words the pages share: comparisons, source names, page order and measured units. Depends on QtTest only.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_36/AiMeasures.js" as Measures
import "../ui/v2_0_0_dev_36/Comparison.js" as Comparison
import "../ui/v2_0_0_dev_36/IconContrast.js" as IconContrast
import "../ui/v2_0_0_dev_36/Measure.js" as Measure
import "../ui/v2_0_0_dev_36/NetworkFormatDecimal.js" as Bytes
import "../ui/v2_0_0_dev_36/Pages.js" as Pages
import "../ui/v2_0_0_dev_36/Sources.js" as Sources
import "../ui/v2_0_0_dev_36/Status.js" as Status
import "../ui/v2_0_0_dev_36/Traffic.js" as Traffic

TestCase {
    name: "Wording"
    function tr(text) { return text; }
    readonly property string today: "2026-12-22"

    function test_comparison_names_what_it_compares_with() {
        compare(Comparison.phrase(tr, {mode: "elapsed"}, "day", "3h"), "vs 3h by this time yesterday");
        compare(Comparison.phrase(tr, {mode: "full_partial"}, "day", "3h"), "Yesterday, full day: 3h");
        compare(Comparison.phrase(tr, {mode: "full"}, "month", "3h"), "vs 3h the previous month");
        compare(Comparison.phrase(tr, {mode: "none"}, "all", "3h"), "");
        compare(Comparison.phrase(tr, {mode: "whole"}, "week", "55h"), "vs 55h in all of last week");
        compare(Comparison.phrase(tr, {mode: "whole"}, "month", ""), "Not recorded last month");
        verify(Comparison.hasPercent({mode: "whole"}, "day") && !Comparison.hasPercent({mode: "uneven", whole: true}, "month"));
        verify(!Comparison.hasPercent({mode: "full_partial"}, "day"), "part of a day has no fair percentage of a whole one");
    }
    function test_an_unrecorded_past_is_named_not_compared() {
        compare(Comparison.phrase(tr, null, "day", ""), "", "nothing is said before a report arrives");
        compare(Comparison.phrase(tr, {mode: "full_partial"}, "day", ""), "Not recorded yesterday");
        compare(Comparison.phrase(tr, {mode: "elapsed"}, "month", ""), "Not recorded last month");
        compare(Comparison.phrase(tr, {mode: "full"}, "month", ""), "Not recorded the month before");
        compare(Comparison.phrase(tr, {mode: "full"}, "custom", ""), "Not recorded the period before");
        compare(Comparison.phrase(tr, {mode: "uneven", running: true}, "month", "94h"), "94h last month, only partly recorded");
        compare(Comparison.phrase(tr, {mode: "uneven", running: false}, "week", "94h"), "94h the week before, only partly recorded");
        verify(!Comparison.hasPercent({mode: "uneven"}, "month"));
    }
    function test_traffic_reads_in_words() {
        const one = Number(8.2).toLocaleString(Qt.locale(), "f", 1);
        compare(Bytes.pair(tr, 8200, 950, true), one + " KB/s in, 950 B/s out");
        compare(Bytes.pair(tr, null, 0), "— in, 0 B out");
    }
    function test_an_unpriced_part_silences_the_change_of_the_cost() {
        const report = share => ({current: {cost: {low_micros: 1000000, high_micros: 1000000, complete: false, tokens: 100, unpriced_tokens: share, unpriced: 0, partial: 0, derived: 0, ranges: []}}, deltas: {cost: {seconds: 5, percent: 50}}});
        compare(Measures.figure(tr, report(3), "cost").delta.percent, 50);
        compare(Measures.figure(tr, report(3), "cost").detail, "");
        compare(Measures.figure(tr, report(84), "cost").delta, null);
        compare(Measures.figure(tr, report(84), "cost").detail, "84% not priced");
    }
    function test_heading_and_ghost_follow_the_shown_period() {
        const locale = Qt.locale("en_US");
        compare(Comparison.heading(tr, "Keys", {kind: "day", anchor: today}, today, 1, locale), "Keys today");
        compare(Comparison.heading(tr, "Keys", {kind: "month", anchor: "2026-11-05"}, today, 1, locale), "Keys last month");
        compare(Comparison.heading(tr, "Keys", {kind: "month", anchor: "2026-08-05"}, today, 1, locale), "Keys in August 2026");
        compare(Comparison.ghostName(tr, {kind: "week", anchor: today}, today, 1), "Last week");
        compare(Comparison.ghostName(tr, {kind: "week", anchor: "2026-11-05"}, today, 1), "Week before");
        compare(Comparison.ghostName(tr, {kind: "all"}, today, 1), "");
    }
    function test_a_change_reads_as_a_percentage() {
        const locale = Qt.locale("en_US"), size = percent => Comparison.changeSize({percent: percent}, locale, "percent");
        compare([size(41.6), size(-4.25), size(9.96), size(-100), size(463.4), size(1240)], ["42%", "4.3%", "10%", "100%", "463%", "1,240%"]);
        compare([size(9999), size(94100)], ["9,999%", "> 9,999%"], "past this the earlier figure was next to nothing");
        compare(Comparison.changeSize({percent: 41.6}, locale), "42%", "a percentage unless something else was chosen");
        compare([size(null), Comparison.changeSize(null, locale, "percent")], ["", ""]);
        compare([Comparison.unchanged({percent: 0.04}, "percent"), Comparison.unchanged({percent: -0.05}, "percent")], [true, false]);
    }
    function test_a_change_reads_as_a_multiplier() {
        const locale = Qt.locale("en_US"), size = percent => Comparison.changeSize({percent: percent}, locale, "multiple");
        compare([size(8), size(45), size(99.4), size(99.6), size(463.4), size(894), size(896), size(1240)], ["1.08×", "1.45×", "1.99×", "2.0×", "5.6×", "9.9×", "10×", "13×"]);
        compare([size(-20), size(-45), size(-99.5), size(-99.6), size(-100)], ["0.80×", "0.55×", "0.01×", "< 0.01×", "0×"], "what is left of the earlier figure");
        compare([size(9800), size(94100)], ["99×", "> 99×"]);
        compare(size(null), "");
        compare([Comparison.unchanged({percent: 0.4}, "multiple"), Comparison.unchanged({percent: -0.5}, "multiple")], [true, false], "nothing reads 1.00×");
        compare(Comparison.changeSize({percent: 45}, Qt.locale("de_DE"), "multiple"), "1,45×");
    }

    function test_iconThatWouldVanish() {
        const white = [Qt.rgba(1, 1, 1, 1), Qt.rgba(0.8, 0.95, 0.72, 1)], black = Qt.rgba(0, 0, 0, 1), light = Qt.rgba(0.96, 0.96, 0.98, 1);
        const tones = IconContrast.remember("white", white);
        verify(IconContrast.vanishes(tones, light));
        verify(!IconContrast.vanishes(tones, black));
        verify(!IconContrast.vanishes(IconContrast.remember("mixed", white.concat([Qt.rgba(0.1, 0.3, 0.8, 1)])), light));
        verify(!IconContrast.vanishes(IconContrast.recall("unread"), light));
    }
    function test_sources_never_show_a_bare_id_when_they_can_be_named() {
        const web = {id: "a", raw_id: "chrome-www.pinterest.com__-Default", name: "", source: "web"};
        compare(Sources.describe(web, tr), "Web app · pinterest.com");
        compare(Sources.describe({raw_id: "com.usebottles.bottles", source: "flatpak"}, tr), "Flatpak · com.usebottles.bottles");
        compare(Sources.title({id: "chrome-github.com__login-Default", name: "chrome-github.com__login-Default"}), "github.com/login");
        compare(Sources.title({id: "code", name: "Visual Studio Code"}), "Visual Studio Code");
        const twins = [{raw_id: "one", name: "Bottles", source: "native"}, {raw_id: "two", name: "Bottles", source: "native"}];
        verify(Sources.label(twins[0], twins, tr) !== Sources.label(twins[1], twins, tr), "two alike sources stay apart");
    }
    function test_every_page_is_reachable_once() {
        compare(new Set(Pages.ORDER).size, Pages.ORDER.length);
        compare(Pages.ORDER.slice().sort(), Object.keys(Pages.PAGES).sort());
        compare(Pages.resolve("tracking"), "settings", "older entry points still open settings");
        compare(Pages.neighbour("settings", 1), "overview");
        compare(Pages.hostOf("aiModels"), "ai");
    }
    function test_missing_measures_are_never_zero() {
        compare(Measure.format(null, "time"), "—");
        compare(Measure.format(0, "m"), "0 m");
        compare(Measure.format(12400, "m"), Number(12.4).toLocaleString(Qt.locale(), "f", 1) + " km");
        compare(Traffic.of({rx: null, tx: null}), null);
        compare(Traffic.of({rx: 5, tx: null}), 5);
        compare(Traffic.change({rx: 10, tx: 10}, {seconds: 5}, {seconds: 5}).percent, 100);
        const open = (received, sent) => Traffic.change({rx: 10, tx: 10}, {seconds: received, open: received < 0}, {seconds: sent, open: sent < 0}).open;
        compare([open(-9, 2), open(-2, 9), open(-1, -1)], [true, false, true], "the sum decides, not one direction");
        compare(Measures.text({}, "cost"), "—");
    }
    function test_only_faults_raise_an_alert() {
        const alerts = Status.alerts({keyboardState: "disabled", pointingState: "tracking", screenState: "awaiting_provider"}, tr);
        compare(Object.keys(alerts), ["screens"], "a pause is the user's choice, not a fault");
    }
}
