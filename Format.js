// Shared display and calendar helpers for the plugin; depends on JavaScript Date.
.pragma library

function dateKey(date) {
    return date.getFullYear() + "-" + String(date.getMonth() + 1).padStart(2, "0") + "-" + String(date.getDate()).padStart(2, "0");
}

function duration(seconds) {
    const minutes = Math.floor(Math.abs(seconds || 0) / 60);
    return Math.floor(minutes / 60) + "h " + (minutes % 60) + "m";
}

function delta(value) {
    if (!value || value.seconds === null || value.seconds === undefined)
        return "—";
    const sign = value.seconds > 0 ? "+" : value.seconds < 0 ? "−" : "";
    const percent = value.percent === null ? "—" : (value.percent > 0 ? "+" : "") + value.percent.toFixed(1) + "%";
    return sign + duration(value.seconds) + " (" + percent + ")";
}

function shifted(selection, direction) {
    const result = Object.assign({}, selection);
    if (result.kind === "custom") {
        const start = new Date(result.start + "T12:00:00");
        const end = new Date(result.end + "T12:00:00");
        // Round calendar-day distance to avoid DST changing a range's length.
        const days = Math.round((end - start) / 86400000) + 1;
        start.setDate(start.getDate() + direction * days);
        end.setDate(end.getDate() + direction * days);
        result.start = dateKey(start);
        result.end = dateKey(end);
        return result;
    }
    const date = new Date((result.anchor || dateKey(new Date())) + "T12:00:00");
    switch (result.kind) {
    case "week": date.setDate(date.getDate() + direction * 7); break;
    case "month": date.setDate(1); date.setMonth(date.getMonth() + direction); break;
    case "year": date.setMonth(0, 1); date.setFullYear(date.getFullYear() + direction); break;
    default: date.setDate(date.getDate() + direction); break;
    }
    result.anchor = dateKey(date);
    return result;
}
