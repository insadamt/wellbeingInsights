// Pure UI logic regression cases; depends on QtTest, no shell or compositor is started.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_38/Presentation.js" as Format
import "../ui/v2_0_0_dev_38/ScreenTime.js" as ScreenTime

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
    function test_running_total_of_yesterday() {
        const points = [[0, 0], [60, 600], [600, 700], [615, 1500], [1440, 9000]];
        compare(ScreenTime.totalAt(points, 300), 650, "an idle stretch is known however long it is");
        compare(ScreenTime.totalAt(points, 615), 1500);
        compare(ScreenTime.totalAt([[0, 0], [1020, 21600], [1440, 30000]], 600), null, "too much could have happened in between");
        compare(ScreenTime.totalAt([], 600), null);
        compare(ScreenTime.totalAt(undefined, 600), null);
    }
    function test_live_screen_time_meets_yesterday_at_the_same_minute() {
        const saved = {current: {start: "2026-12-22", total: 100}, previous: {total: 9000, observed_days: 1, app_usage: 8000, average: 9000}, comparison: {available: true}, comparison_basis: {mode: "full_partial"}, total_delta: {seconds: -8900, percent: -98}};
        const basis = pace => ({counters: {active: 100, apps: {}, offset: 0, offset_apps: {}}, aliases: {}, identities: {}, previous_apps: {}, pace: pace});
        const day = {active: 1000, apps: {editor: 900}};
        const paced = ScreenTime.liveReport(saved, basis([[0, 0], [540, 500], [555, 800], [1440, 9000]]), [day], id => id, 555);
        compare([paced.comparison_basis.mode, paced.previous.total, paced.total_delta.seconds, paced.total_delta.percent], ["elapsed", 800, 200, 25]);
        compare(paced.app_usage_delta.seconds, null, "apps have no running total");
        const whole = ScreenTime.liveReport(saved, basis([]), [day], id => id, 555);
        compare([whole.comparison_basis.mode, whole.previous.total, whole.total_delta.seconds], ["full_partial", 9000, -8000]);
        const quiet = ScreenTime.liveReport(saved, basis([[0, 0], [540, 40], [555, 50], [1440, 9000]]), [], id => id, 555);
        compare([quiet.comparison_basis.mode, quiet.total_delta.seconds], ["elapsed", 50], "before DMS reports today the saved total is compared");
    }
    function test_live_screen_time_set_against_all_of_yesterday() {
        const saved = {current: {start: "2026-12-22", total: 100}, previous: {total: 4000, observed_days: 1, app_usage: 3000, average: 4000}, comparison: {available: true}, comparison_basis: {mode: "whole", whole: true}, total_delta: {seconds: -3900, percent: -97.5, open: true}};
        const basis = {counters: {active: 100, apps: {}, offset: 0, offset_apps: {}}, aliases: {editor: "e"}, identities: {e: {id: "editor", canonical_id: "e", name: "Editor"}}, previous_apps: {e: 3000}, pace: []};
        const live = active => ScreenTime.liveReport(saved, basis, [{active: active, apps: {editor: active}}], id => id, 555);
        const under = live(1000), over = live(5000);
        compare([under.comparison_basis.mode, under.total_delta.percent, under.total_delta.open, under.app_usage_delta.open, under.apps[0].delta.open], ["whole", -75, true, true, true]);
        compare(under.average_delta.open, undefined, "an average can really be lower");
        compare([over.total_delta.percent, over.total_delta.open, over.apps[0].delta.open], [25, undefined, undefined], "past yesterday it is more");
    }
    // The same cases as test_archive.py, so today reads the same live and saved.
    function test_a_counter_that_comes_back_short_is_not_counted_twice_live() {
        const saved = {current: {start: "2026-12-22", total: 5037}, previous: null, comparison: {available: false}, comparison_basis: {mode: "none"}, total_delta: {seconds: null, percent: null}};
        const basis = {counters: {active: 5037, apps: {editor: 4037, browser: 1000}, offset: 0, offset_apps: {}}, aliases: {}, identities: {}, previous_apps: {}, pace: []};
        const total = (...samples) => ScreenTime.liveReport(saved, basis, samples, id => id, 555).current.total;
        const short = {active: 5000, apps: {editor: 4000, browser: 1000}};
        compare(total(short), 5037, "the higher reading stands");
        compare(total(short, {active: 5100, apps: {editor: 4000, browser: 1100}}), 5100, "until the count has caught up");
        compare(total({active: 100, apps: {editor: 100}}), 5137, "a new count adds up");
    }
    function test_the_exact_difference_behind_a_change() {
        compare(Format.deltaTime({seconds: -2700, percent: -75}), "−45m");
        compare(Format.deltaTime({seconds: 3300, percent: 8.5}), "+55m");
        compare(Format.deltaTime({seconds: -28, percent: null}), "−28s");
        compare(Format.deltaTime({seconds: 12, percent: 50}, "switches"), "+12");
        compare(Format.deltaTime({seconds: null, percent: null}), "—");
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
