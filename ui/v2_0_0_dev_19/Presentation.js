// UI date, chart, and label helpers; delegates established archive formatting to the shared module.
.pragma library
.import "../../Format.js" as Shared

function dateKey(date) { return Shared.dateKey(date); }
function duration(seconds) { return Shared.duration(seconds); }
function metricLabel(metric) {
    if (metric === "openings") return "App openings";
    if (metric === "switches") return "App switches";
    return "Screen time";
}
function measurement(value, metric) {
    if (value == null) return "—";
    return !metric || metric === "screen_time" ? compactDuration(value)
        : Number(Math.abs(value)).toLocaleString(Qt.locale(), "f", Number.isInteger(value) ? 0 : 1);
}
function reportValue(report, key) {
    if (!report || (report.metric && report.metric !== "screen_time" && !report.current.observed_days)) return "—";
    return measurement(report.current[key], report.metric);
}
function delta(value, metric) {
    if (value?.seconds === null || value?.seconds === undefined)
        return "—";
    const time = deltaTime(value, metric);
    return value.percent == null ? time : time + " (" + deltaPercent(value) + ")";
}
function deltaTime(value, metric) {
    if (value?.seconds === null || value?.seconds === undefined)
        return "—";
    const sign = value.seconds > 0 ? "+" : value.seconds < 0 ? "−" : "";
    return sign + measurement(value.seconds, metric);
}
function deltaPercent(value) {
    if (value?.percent == null) return "—";
    const rounded = Math.abs(value.percent).toFixed(1);
    const sign = Number(rounded) === 0 ? "" : value.percent < 0 ? "−" : "+";
    return sign + rounded + "%";
}
function shifted(selection, direction) { return Shared.shifted(selection, direction); }

function parseDate(value) {
    if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value))
        return null;
    const date = new Date(value + "T12:00:00");
    return Number.isFinite(date.getTime()) && dateKey(date) === value && date.getFullYear() >= 2 ? date : null;
}

function validSelection(selection, today) {
    if (!["day", "week", "month", "year", "custom", "all"].includes(selection.kind))
        return false;
    if (selection.kind === "all")
        return true;
    if (selection.kind === "custom")
        return !!parseDate(selection.start) && !!parseDate(selection.end) && selection.start <= selection.end && selection.end <= today;
    return !!parseDate(selection.anchor) && selection.anchor <= today;
}

function compactDuration(seconds) {
    const wholeSeconds = Math.floor(Math.abs(seconds || 0));
    if (wholeSeconds > 0 && wholeSeconds < 60) return wholeSeconds + "s";
    const minutes = Math.floor(wholeSeconds / 60);
    return minutes < 60 ? minutes + "m" : Math.floor(minutes / 60) + "h " + minutes % 60 + "m";
}

// Axis ticks are whole steps, so the smaller unit appears only when it is needed: 45m, 6h, 1h 30m.
function axisDuration(seconds) {
    if (!seconds) return "0";
    if (seconds < 60) return seconds + "s";
    const minutes = Math.round(seconds / 60);
    return minutes < 60 ? minutes + "m" : minutes % 60 === 0 ? (minutes / 60).toLocaleString(Qt.locale(), "f", 0) + "h" : Math.floor(minutes / 60) + "h " + minutes % 60 + "m";
}

function periodLabel(period, kind, locale) {
    if (!period)
        return "—";
    const start = parseDate(period.start);
    const end = parseDate(period.end);
    if (!start || !end)
        return "—";
    if (kind === "month")
        return start.toLocaleDateString(locale, "MMMM yyyy");
    if (kind === "year")
        return start.toLocaleDateString(locale, "yyyy");
    if (period.start === period.end)
        return start.toLocaleDateString(locale, "ddd, d MMM yyyy");
    return start.toLocaleDateString(locale, "d MMM") + " – " + end.toLocaleDateString(locale, "d MMM yyyy");
}

// Derive labels from the selection so a pending query cannot show the previous period's dates.
function selectionBounds(selection, today, firstDay) {
    if (selection.kind === "custom") return {start: selection.start, end: selection.end};
    const start = parseDate(selection.anchor || today);
    if (!start) return null;
    if (selection.kind === "week") start.setDate(start.getDate() - (start.getDay() - firstDay + 7) % 7);
    if (selection.kind === "month") start.setDate(1);
    if (selection.kind === "year") start.setMonth(0, 1);
    const end = new Date(start);
    if (selection.kind === "week") end.setDate(end.getDate() + 6);
    if (selection.kind === "month") end.setMonth(end.getMonth() + 1, 0);
    if (selection.kind === "year") end.setMonth(11, 31);
    return {start: dateKey(start), end: dateKey(end)};
}

function chartBuckets(report) {
    if (!report)
        return [];
    if (!["week", "month", "year"].includes(report.period))
        return report.chart || [];
    const source = {};
    for (const bucket of report.chart || [])
        source[bucket.date] = bucket;
    const cursor = parseDate(report.current.start);
    const end = parseDate(report.current.end);
    const result = [];
    if (!cursor || !end)
        return report.chart || [];
    while (cursor <= end) {
        const key = report.period === "year" ? dateKey(cursor).slice(0, 7) : dateKey(cursor);
        result.push(source[key] || {date: key, seconds: 0, observed_days: 0});
        if (report.period === "year")
            cursor.setMonth(cursor.getMonth() + 1);
        else
            cursor.setDate(cursor.getDate() + 1);
    }
    return result;
}

// "just now", "12 min ago", "3h ago", "yesterday 14:05", "3 Dec": how long ago something was last seen.
function since(value, now, tr, locale) {
    const date = new Date(value), minutes = Math.floor((now - date) / 60000);
    if (!value || !Number.isFinite(date.getTime())) return "";
    if (minutes < 2) return tr("just now");
    if (minutes < 60) return tr("%1 min ago").arg(minutes);
    const time = date.toLocaleTimeString(locale, "HH:mm");
    if (dateKey(date) === dateKey(now)) return minutes < 360 ? tr("%1h ago").arg(Math.floor(minutes / 60)) : tr("today %1").arg(time);
    const yesterday = new Date(now);
    yesterday.setDate(yesterday.getDate() - 1);
    if (dateKey(date) === dateKey(yesterday)) return tr("yesterday %1").arg(time);
    return date.toLocaleDateString(locale, date.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
}
