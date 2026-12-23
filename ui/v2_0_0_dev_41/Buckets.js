// Names, axis labels and drill-down targets of chart buckets, recognised by the shape of their key:
// "14:00" is an hour, "2026-12-22" a day, "2026-12" a month and "2026" a year. Depends on Presentation dates.
.pragma library
.import "Presentation.js" as Dates

function unitOf(key) {
    return /^\d{2}:\d{2}$/.test(key) ? "hour" : key?.length === 10 ? "date" : key?.length === 7 ? "month" : "year";
}

function dateOf(key) {
    const unit = unitOf(key);
    return unit === "hour" ? null : Dates.parseDate(unit === "date" ? key : unit === "month" ? key + "-01" : key + "-01-01");
}

function title(key, locale) {
    if (!key) return "";
    const unit = unitOf(key);
    if (unit === "hour") return key + " – " + String((Number(key.slice(0, 2)) + 1) % 24).padStart(2, "0") + ":00";
    const date = dateOf(key);
    return date === null ? key : unit === "date" ? date.toLocaleDateString(locale, "ddd, d MMM") : unit === "month" ? date.toLocaleDateString(locale, "MMMM yyyy") : key;
}

function axisLabel(key, count, locale) {
    const unit = unitOf(key);
    if (unit === "hour") return key.slice(0, 2);
    const date = dateOf(key);
    if (date === null) return key;
    if (unit === "date") return count <= 7 ? date.toLocaleDateString(locale, "ddd d") : count <= 31 ? String(date.getDate()) : date.toLocaleDateString(locale, "d MMM");
    return unit === "month" ? date.toLocaleDateString(locale, count > 12 ? "MMM yy" : "MMM") : key;
}

// Which buckets carry an axis label when at most `room` labels fit; hours land on 0, 6, 12, 18 and days on 1, 5, 10.
function ticks(keys, room) {
    const count = keys?.length ?? 0;
    if (count === 0) return [];
    const unit = unitOf(keys[0]);
    const strides = unit === "hour" ? [1, 2, 3, 6, 12] : unit === "date" && count > 7 ? [1, 2, 5, 7, 10, 14, 30] : [1, 2, 3, 4, 6, 12, 24];
    const stride = strides.find(step => count / step <= Math.max(2, room)) ?? Math.ceil(count / Math.max(2, room));
    const monthly = unit === "date" && count >= 28 && count <= 31 && keys[0].endsWith("-01");
    const result = [];
    for (let index = 0; index < count; index++) {
        // A month reads 1, 5, 10, 15 when sparse and 1, 3, 5 when dense; never 1 beside 2.
        if (monthly && stride > 2 ? index === 0 || (index + 1) % stride === 0 : index % stride === 0) result.push(index);
    }
    return result;
}

// The selection a bucket opens, or null when there is nothing finer to show.
function target(key) {
    const unit = unitOf(key);
    return unit === "date" ? {kind: "day", anchor: key} : unit === "month" ? {kind: "month", anchor: key + "-01"}
        : unit === "year" ? {kind: "year", anchor: key + "-01-01"} : null;
}

// Index of the bucket holding "now", or -1 when the period is over.
function currentIndex(keys, today, hour) {
    if (!keys?.length) return -1;
    const unit = unitOf(keys[0]);
    if (unit === "hour") return hour ?? -1;
    return keys.indexOf(unit === "date" ? today : unit === "month" ? today.slice(0, 7) : today.slice(0, 4));
}
