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
    return value === "elapsed" || value === "full";
}

function previousValue(current, delta) {
    const change = delta?.seconds ?? delta?.value;
    if (change === null || change === undefined || current === null || current === undefined) return null;
    return current - change;
}

// One sentence naming what the number is compared with, e.g. "vs 1,240 by this time yesterday".
function phrase(tr, basis, period, previousText) {
    if (!previousText) return "";
    const kind = mode(basis, period);
    if (kind === "none") return "";
    if (kind === "full_partial")
        return tr("Yesterday, full day: %1").arg(previousText);
    if (kind === "elapsed") {
        const elapsed = {day: tr("vs %1 by this time yesterday"), week: tr("vs %1 at this point last week"),
            month: tr("vs %1 at this point last month"), year: tr("vs %1 at this point last year")}[period];
        if (elapsed) return elapsed.arg(previousText);
    }
    const full = {day: tr("vs %1 the previous day"), week: tr("vs %1 the previous week"),
        month: tr("vs %1 the previous month"), year: tr("vs %1 the previous year")}[period]
        ?? tr("vs %1 the previous period");
    return full.arg(previousText);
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
