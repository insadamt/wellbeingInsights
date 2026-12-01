// Calendar drafts and stale-result guards are checked directly without a display or DMS session.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_10/Calendar.js" as Calendar
import "../ui/v2_0_0_dev_10/Presentation.js" as Dates
import "../ui/v2_0_0_dev_10/ViewState.js" as ViewState

TestCase {
    name: "WellbeingCalendar"
    function test_leapYearAndFirstWeekday() {
        const monday = Calendar.cells("2024-02-01", 1);
        compare(monday[0].key, "2024-01-29");
        compare(monday.length, 42);
        verify(monday.some(day => day.key === "2024-02-29" && day.inMonth));
        compare(Calendar.cells("2024-02-01", 0)[0].key, "2024-01-28");
        verify(!Calendar.cells("2025-02-01", 1).some(day => day.key === "2025-02-29"));
    }
    function test_monthYearAndKeyboardNavigation() {
        compare(Calendar.shiftMonth("2026-12-15", 1), "2027-01-01");
        compare(Calendar.shiftMonth("2026-01-15", -1), "2025-12-01");
        compare(Calendar.shiftDay("2024-02-28", 1), "2024-02-29");
        compare(Calendar.shiftDay("2024-02-29", 1), "2024-03-01");
    }
    function test_periodLabelsFollowSelectionBeforeAQueryFinishes() {
        compare(Dates.selectionBounds({kind: "day", anchor: "2024-02-29"}, "2026-11-16", 1), {start: "2024-02-29", end: "2024-02-29"});
        compare(Dates.selectionBounds({kind: "week", anchor: "2026-11-15"}, "2026-11-16", 1), {start: "2026-11-09", end: "2026-11-15"});
        compare(Dates.selectionBounds({kind: "week", anchor: "2026-11-15"}, "2026-11-16", 0), {start: "2026-11-15", end: "2026-11-21"});
        compare(Dates.selectionBounds({kind: "month", anchor: "2024-02-29"}, "2026-11-16", 1), {start: "2024-02-01", end: "2024-02-29"});
        compare(Dates.selectionBounds({kind: "year", anchor: "2024-02-29"}, "2026-11-16", 1), {start: "2024-01-01", end: "2024-12-31"});
        compare(Dates.selectionBounds({kind: "custom", start: "2024-02-28", end: "2024-03-01"}, "2026-11-16", 1), {start: "2024-02-28", end: "2024-03-01"});
    }
    function test_rangeDraftDoesNotMutateCommittedSelection() {
        const original = {kind: "custom", start: "2026-11-01", end: "2026-11-10"};
        const first = Calendar.choose(original, "2026-11-05");
        compare(original.end, "2026-11-10");
        compare(first.start, "2026-11-05");
        compare(first.end, "");
        const restart = Calendar.choose(first, "2026-11-03");
        compare(restart.start, "2026-11-03");
        const complete = Calendar.choose(restart, "2026-11-08");
        verify(Dates.validSelection(complete, "2026-11-16"));
        verify(Calendar.highlighted("2026-11-05", complete, 1));
        verify(!Dates.validSelection(Calendar.choose({kind: "day"}, "2026-11-17"), "2026-11-16"));
    }
    function test_weekHighlightAndTypedDates() {
        verify(Calendar.highlighted("2026-11-09", {kind: "week", anchor: "2026-11-15"}, 1));
        verify(!Calendar.highlighted("2026-11-16", {kind: "week", anchor: "2026-11-15"}, 1));
        verify(!Dates.validSelection({kind: "day", anchor: "2026-02-30"}, "2026-11-16"));
        verify(Dates.validSelection({kind: "day", anchor: "2024-02-29"}, "2026-11-16"));
    }
    function test_lateAppOrPeriodResultsAreRejected() {
        verify(!ViewState.matches({request_token: "old", app_id: "editor"}, "latest", "editor"));
        verify(!ViewState.matches({request_token: "latest", app_id: "browser"}, "latest", "editor"));
        verify(ViewState.matches({request_token: "latest", app_id: "editor"}, "latest", "editor"));
        verify(!ViewState.matches({request_token: "latest"}, "", ""));
        verify(ViewState.matches({request_token: "period:2"}, "period:2", ""));
    }
}
