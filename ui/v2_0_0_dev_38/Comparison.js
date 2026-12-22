// Plain-words comparison lines and trend labels for summary bands; depends on Presentation.js dates and a caller-supplied translator.
.pragma library
.import "Presentation.js" as Dates

// =============================================================================
// Comparison basis
// =============================================================================

// Reports without the helper's comparison_basis predate pacing and always compared full periods.
function mode(basis, period) {
    if (period === "all") return "none";
    return basis?.mode ?? "full";
}

function hasPercent(basis, period) {
    const value = mode(basis, period);
    return ["elapsed", "full", "whole"].includes(value);
}

function before(tr, running, period) {
    return (running ? {day: tr("yesterday"), week: tr("last week"), month: tr("last month"), year: tr("last year")}
        : {day: tr("the day before"), week: tr("the week before"), month: tr("the month before"), year: tr("the year before")})[period] ?? tr("the period before");
}

// One sentence naming what the number is compared with, e.g. "vs 1,240 by this time yesterday". An earlier period
// without records, or recorded only in part, says so: a blank would read as "no change".
function phrase(tr, basis, period, previousText) {
    if (!basis) return "";
    const kind = mode(basis, period);
    if (kind === "none") return "";
    const earlier = before(tr, kind === "uneven" ? basis.running : kind !== "full", period);
    if (!previousText) return tr("Not recorded %1").arg(earlier);
    if (kind === "uneven") return tr("%1 %2, only partly recorded").arg(previousText).arg(earlier);
    if (kind === "full_partial") return tr("Yesterday, full day: %1").arg(previousText);
    if (kind === "elapsed") {
        const elapsed = {day: tr("vs %1 by this time yesterday"), week: tr("vs %1 at this point last week"),
            month: tr("vs %1 at this point last month"), year: tr("vs %1 at this point last year")}[period];
        if (elapsed) return elapsed.arg(previousText);
    }
    if (kind === "whole") {
        const all = {day: tr("vs %1 in all of yesterday"), week: tr("vs %1 in all of last week"),
            month: tr("vs %1 in all of last month"), year: tr("vs %1 in all of last year")}[period];
        if (all) return all.arg(previousText);
    }
    const full = {day: tr("vs %1 the previous day"), week: tr("vs %1 the previous week"),
        month: tr("vs %1 the previous month"), year: tr("vs %1 the previous year")}[period]
        ?? tr("vs %1 the previous period");
    return full.arg(previousText);
}

// =============================================================================
// Naming the shown period
// =============================================================================

// How far the selection lies behind the present: 0 is the current period, 1 the one before, otherwise 2.
function distance(selection, today, firstDay) {
    const shown = Dates.selectionBounds(selection, today, firstDay);
    let present = {kind: selection.kind, anchor: today};
    for (let step = 0; step < 2; step++) {
        if (Dates.selectionBounds(present, today, firstDay)?.start === shown?.start) return step;
        present = Dates.shifted(present, -1);
    }
    return 2;
}

// "Key presses today", "Key presses in November 2026": what the big number counts and when.
function heading(tr, label, selection, today, firstDay, locale) {
    if (selection.kind === "all") return tr("%1 of all time").arg(label);
    const dates = Dates.periodLabel(Dates.selectionBounds(selection, today, firstDay), selection.kind, locale);
    if (selection.kind === "custom") return tr("%1, %2").arg(label).arg(dates);
    const near = {day: [tr("%1 today"), tr("%1 yesterday")], week: [tr("%1 this week"), tr("%1 last week")],
        month: [tr("%1 this month"), tr("%1 last month")], year: [tr("%1 this year"), tr("%1 last year")]}[selection.kind];
    const step = distance(selection, today, firstDay);
    if (near && step < 2) return near[step].arg(label);
    return (selection.kind === "month" || selection.kind === "year" ? tr("%1 in %2") : tr("%1, %2")).arg(label).arg(dates);
}

// Name of the period drawn behind the bars.
function ghostName(tr, selection, today, firstDay) {
    if (selection.kind === "all") return "";
    if (selection.kind === "custom") return tr("Period before");
    const current = distance(selection, today, firstDay) === 0;
    return current ? {day: tr("Yesterday"), week: tr("Last week"), month: tr("Last month"), year: tr("Last year")}[selection.kind]
        : {day: tr("Day before"), week: tr("Week before"), month: tr("Month before"), year: tr("Year before")}[selection.kind];
}
function shownName(tr, selection, today, firstDay) {
    if (selection.kind === "all" || selection.kind === "custom" || distance(selection, today, firstDay) > 0) return tr("Selected");
    return {day: tr("Today"), week: tr("This week"), month: tr("This month"), year: tr("This year")}[selection.kind];
}

// =============================================================================
// Size of a change
// =============================================================================

// What a period that still runs is compared with: the same stretch of the one before, or all of it.
const COMPARED_WITH = ["point", "whole"];

// "percent" says how much more or less there is (45%), "multiple" how many times as much (1.45×, 0.55×).
const CHANGE_STYLES = ["percent", "multiple"];
// Text sizes that hold the longest of either style with its arrow.
const CHANGE_ROOM = 5;

// Too small to be seen in the chosen style, where it would read 0.0% or 1.00×.
function unchanged(delta, style) { return Math.abs(delta.percent) < (style === "multiple" ? 0.5 : 0.05); }

// The arrow beside it already says which way. Past the largest figure of a style the earlier one was next to nothing, so a
// longer number would say no more.
function changeSize(delta, locale, style) {
    if (delta?.percent === null || delta?.percent === undefined) return "";
    const number = (value, digits) => Number(value).toLocaleString(locale, "f", digits);
    if (style === "multiple") {
        const times = 1 + delta.percent / 100;
        if (times > 99) return "> " + number(99, 0) + "×";
        if (times > 0 && times < 0.005) return "< " + number(0.01, 2) + "×";
        return number(times, times === 0 || times >= 9.95 ? 0 : times < 1.995 ? 2 : 1) + "×";
    }
    const size = Math.abs(delta.percent);
    return size > 9999 ? "> " + number(9999, 0) + "%" : number(size, size >= 9.95 ? 0 : 1) + "%";
}

// =============================================================================
// Trend labels
// =============================================================================

function trendCaption(tr, period) {
    return {day: tr("Last 7 days"), week: tr("Last 7 weeks"), month: tr("Last 7 months"), year: tr("Last 7 years")}[period] ?? "";
}

function barLabel(entry, period, locale) {
    const start = Dates.parseDate(entry?.start);
    if (!start) return "";
    if (period === "day") return start.toLocaleDateString(locale, "ddd").slice(0, 2);
    if (period === "week") return start.toLocaleDateString(locale, "d/M");
    if (period === "month") return start.toLocaleDateString(locale, "MMM").slice(0, 3);
    return start.toLocaleDateString(locale, "yy");
}

function barTitle(entry, period, locale) {
    return Dates.periodLabel(entry, period, locale);
}
