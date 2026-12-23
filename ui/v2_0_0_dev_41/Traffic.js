// Combines received and sent traffic without turning missing data into zero.
.pragma library
.import "NetworkFormatDecimal.js" as Bytes

function of(point, part) {
    if (!point) return null;
    if (part === "rx" || part === "tx") return point[part] ?? null;
    return point.rx === null && point.tx === null || point.rx === undefined && point.tx === undefined ? null : (point.rx ?? 0) + (point.tx ?? 0);
}
// Change of the sum from the two separate changes.
function change(current, rx, tx) {
    if (rx?.seconds === null || rx?.seconds === undefined || tx?.seconds === null || tx?.seconds === undefined) return null;
    const difference = rx.seconds + tx.seconds, before = (of(current) ?? 0) - difference;
    return {seconds: difference, percent: before > 0 ? difference / before * 100 : null, open: difference < 0 && (rx.open === true || tx.open === true)};
}
function trend(entries, part) {
    return (entries ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed, value: of(entry.values, part) ?? 0}));
}
function tick(value) { return value === 0 ? "0" : Bytes.bytes(value).replace(/[.,]0(?=\s)/, ""); }
function duration(milliseconds) {
    if (milliseconds === null || milliseconds === undefined) return "—";
    const seconds = Math.round(milliseconds / 1000), hours = Math.floor(seconds / 3600), minutes = Math.floor(seconds / 60) % 60;
    return hours ? hours + "h " + minutes + "m" : minutes ? minutes + "m" : seconds + "s";
}
