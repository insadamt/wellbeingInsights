// Chart logic: axis steps, bucket names, labels and drill-down, and mirrored coordinates. Depends on QtTest only.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_36/BarMotion.js" as BarMotion
import "../ui/v2_0_0_dev_36/Buckets.js" as Buckets
import "../ui/v2_0_0_dev_36/Mirror.js" as Mirror
import "../ui/v2_0_0_dev_36/Scale.js" as Scale
import "../ui/v2_0_0_dev_36/Tone.js" as Tone

TestCase {
    name: "Charts"
    readonly property var english: Qt.locale("en_US")
    function days(first, count) { return Array.from({length: count}, (_, index) => "2026-12-" + String(first + index).padStart(2, "0")); }

    function test_axis_uses_steps_people_read() {
        compare(Scale.axis(3600, true, 0), {top: 3600, ticks: [0, 900, 1800, 2700, 3600]});
        const day = Scale.axis(9 * 3600 + 60, true, 0);
        verify(day.top >= 9 * 3600 + 60 && day.ticks.every(tick => tick % 3600 === 0), "hours stay whole");
        compare(Scale.axis(4790, false, 0).top, 6000);
        compare(Scale.axis(0, false, 0).ticks, [0], "an empty chart has no invented scale");
        for (const peak of [1, 7, 33, 480, 5210, 1.3e9]) {
            const axis = Scale.axis(peak, false, 0);
            verify(axis.top >= peak && axis.ticks.length >= 2 && axis.ticks.length <= 5, String(peak));
        }
    }
    function test_buckets_are_recognised_by_their_key() {
        compare(["14:00", "2026-12-22", "2026-12", "2026"].map(Buckets.unitOf), ["hour", "date", "month", "year"]);
        compare(Buckets.title("23:00", english), "23:00 – 00:00");
        compare(Buckets.title("2026-12", english), "December 2026");
    }
    function test_a_click_opens_the_finer_period() {
        compare(Buckets.target("2026-12-22"), {kind: "day", anchor: "2026-12-22"});
        compare(Buckets.target("2026-12"), {kind: "month", anchor: "2026-12-01"});
        compare(Buckets.target("2025"), {kind: "year", anchor: "2025-01-01"});
        compare(Buckets.target("14:00"), null, "an hour has nothing finer");
    }
    function test_axis_labels_leave_room_and_land_on_round_days() {
        const month = days(1, 31);
        compare(Buckets.ticks(month, 8).map(index => index + 1), [1, 5, 10, 15, 20, 25, 30]);
        compare(Buckets.ticks(days(1, 7), 7).length, 7);
        const hours = Array.from({length: 24}, (_, hour) => String(hour).padStart(2, "0") + ":00");
        verify(Buckets.ticks(hours, 6).every(hour => hour % 6 === 0));
        compare(Buckets.ticks([], 6), []);
    }
    function test_only_a_running_period_has_a_current_bucket() {
        compare(Buckets.currentIndex(days(20, 7), "2026-12-22", 9), 2);
        compare(Buckets.currentIndex(days(1, 7), "2026-12-22", 9), -1);
        compare(Buckets.currentIndex(["00:00", "01:00"], "2026-12-22", 1), 1);
        compare(Buckets.currentIndex(["00:00", "01:00"], "2026-12-22", null), -1, "a past day has no current hour");
    }
    function test_coordinates_mirror() {
        compare(Mirror.place(false, 100, 10, 30), 10);
        compare(Mirror.place(true, 100, 10, 30), 60);
    }
    // More is red and less is green, and both must be readable as small text on any theme.
    function test_change_colours_reach_text_contrast_data() {
        return [
            {tag: "black theme", surface: "#000000", ink: "#e6f0ff", error: "#dd0000"},
            {tag: "light theme with a pastel red", surface: "#f7f9ff", ink: "#181c20", error: "#f2b8b5"},
            {tag: "grey theme", surface: "#1e1f22", ink: "#e3e3e3", error: "#ffb4ab"}
        ];
    }
    function test_change_colours_reach_text_contrast(row) {
        const theme = {surface: Qt.color(row.surface), surfaceText: Qt.color(row.ink), error: Qt.color(row.error), warning: Qt.color("#ff9800")};
        for (const color of [Tone.increase(theme), Tone.decrease(theme), Tone.caution(theme)]) verify(Tone.contrast(color, theme.surface) >= 4.5);
        const more = Tone.increase(theme), less = Tone.decrease(theme);
        verify(more.r > more.g && more.r > more.b, "more stays red");
        verify(less.g > less.r && less.g > less.b, "less stays green");
    }

    function test_barsMoveFromWhereTheyStand() {
        const from = BarMotion.shares([0, 10, null], 3, 20), to = BarMotion.shares([20, 5, 40], 3, 20);
        compare(from, [0, 0.5, 0]);
        compare(to, [1, 0.25, 1]);
        for (let index = 0; index < 3; index++) {
            compare(BarMotion.at(from, to, index, 0, true), from[index]);
            compare(BarMotion.at(from, to, index, 1, true), to[index]);
        }
        // Rising one after another: the first bar has left before the last one starts.
        verify(BarMotion.at(from, to, 0, 0.2, true) > 0.5);
        compare(BarMotion.at(from, to, 2, 0.2, true), 0);
        // A bar the chart did not have before rises from the baseline.
        compare(BarMotion.at([], to, 2, 0, false), 0);
        verify(BarMotion.same(to, [1, 0.25, 1]) && !BarMotion.same(to, [1, 0.25]));
    }
}
