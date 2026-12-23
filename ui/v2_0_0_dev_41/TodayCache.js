// Validates same-local-day cache reuse; no storage or UI dependencies.
.pragma library

function isToday(selection, date) { return selection.kind === "day" && (selection.anchor || date) === date; }
function snapshot(report, date) {
    return report?.period === "day" && report.current?.start === date && report.current?.end === date ? report : null;
}
