// Formats measured values by unit for figures, tooltips and axis ticks. Missing stays "—", never zero.
.pragma library
.import "Presentation.js" as Dates

function plain(value, decimals) { return Number(value).toLocaleString(Qt.locale(), "f", decimals); }
function short(value) {
    const size = Math.abs(value);
    return size >= 1e9 ? plain(value / 1e9, 1) + "B" : size >= 1e6 ? plain(value / 1e6, 1) + "M" : size >= 1e5 ? plain(value / 1e3, 0) + "K" : plain(value, 0);
}

function format(value, unit) {
    if (value === null || value === undefined) return "—";
    const size = Math.abs(value);
    switch (unit) {
    case "time": return Dates.compactDuration(size);
    case "m": return size >= 1000 ? plain(size / 1000, size >= 1e5 ? 0 : 1) + " km" : plain(size, size >= 100 || size === 0 ? 0 : 1) + " m";
    case "px": return short(size) + " px";
    case "rate": return plain(size, 1);
    default: return plain(size, 0);
    }
}

function tick(value, unit) {
    if (unit === "time") return Dates.axisDuration(value);
    if (unit === "m") return value === 0 ? "0" : value >= 1000 ? plain(value / 1000, value % 1000 === 0 ? 0 : 1) + " km" : plain(value, value < 1 ? 2 : value < 10 && value % 1 !== 0 ? 1 : 0) + " m";
    return short(value);
}

// Signed exact difference for a change's tooltip.
function difference(delta, unit) {
    const change = delta?.value ?? delta?.seconds;
    if (change === null || change === undefined) return "";
    return (change > 0 ? "+" : change < 0 ? "−" : "") + format(change, unit);
}
// Reports call the difference `value`; Change and Headline call it `seconds`.
function delta(entry) { return entry ? {seconds: entry.value ?? entry.seconds, percent: entry.percent, open: entry.open === true} : null; }
