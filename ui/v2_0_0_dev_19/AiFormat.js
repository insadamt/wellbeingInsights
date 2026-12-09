// Formats AI Activity counts, token totals, estimated API cost, bill VAT and readable dates; missing
// or unreported values stay distinct from zero. Date keys are local YYYY-MM-DD strings.
.pragma library

const AGENTS = {codex: "Codex", claude: "Claude Code"};
const AGENT_ICONS = {codex: "terminal", claude: "smart_toy"};

function agentName(id) { return AGENTS[id] ?? id; }
function agentIcon(id) { return AGENT_ICONS[id] ?? "smart_toy"; }

function count(value) {
    if (value === null || value === undefined) return "—";
    return Number(value).toLocaleString(Qt.locale(), "f", 0);
}

// Compact token totals: 6.52B, 108.5M, 1,330.
function tokens(value) {
    if (value === null || value === undefined) return "—";
    const units = [[1e12, "T"], [1e9, "B"], [1e6, "M"], [1e3, "K"]];
    const amount = Math.abs(Number(value));
    for (const [size, suffix] of units) {
        if (amount >= size * 10 || (size >= 1e6 && amount >= size)) {
            const scaled = amount / size;
            return (value < 0 ? "−" : "") + scaled.toLocaleString(Qt.locale(), "f", scaled < 10 ? 2 : scaled < 100 ? 1 : 0) + suffix;
        }
    }
    return (value < 0 ? "−" : "") + count(amount);
}

// Hover text of a comparison: the absolute change only, signed like the Wellbeing and Network badges.
function change(delta, compact) {
    if (!delta || delta.seconds === null || delta.seconds === undefined) return "";
    const sign = delta.seconds > 0 ? "+" : delta.seconds < 0 ? "−" : "";
    const amount = Math.abs(delta.seconds);
    return sign + (compact ? tokens(amount) : count(amount));
}

// An account's API value (lower estimate) as a fraction of what it was billed; null unless every bill
// is in USD like the estimate, so currencies are never mixed.
function valueShare(account) {
    const spent = account?.spent ?? [];
    const low = account?.usage?.cost?.low_micros ?? null;
    if (spent.length !== 1 || spent[0].currency !== "USD" || !spent[0].amount_cents || low === null) return null;
    return low / 1e4 / spent[0].amount_cents;
}

// Table cell for a comparison: signed whole percent, newText when there was nothing before, or a dash.
function percentChange(delta, newText) {
    if (!delta || delta.seconds === null || delta.seconds === undefined) return "—";
    if (delta.percent === null || delta.percent === undefined) return delta.seconds > 0 ? newText : "—";
    return (delta.percent > 0 ? "+" : delta.percent < 0 ? "−" : "") + Math.abs(delta.percent).toLocaleString(Qt.locale(), "f", 0) + "%";
}

// Hover text of a cost comparison: the signed change of the lower estimate in USD.
function costChange(delta) {
    if (!delta || delta.seconds === null || delta.seconds === undefined) return "";
    return (delta.seconds > 0 ? "+" : delta.seconds < 0 ? "−" : "") + usd(Math.abs(delta.seconds));
}

// Chart axis and hover value per metric; cost values are micro-dollars.
function measure(value, metric) {
    if (metric === "cost") return usd(value);
    return metric === "tokens" ? tokens(value) : count(value);
}

function percent(fraction) {
    return (fraction * 100).toLocaleString(Qt.locale(), "f", fraction > 0 && fraction < 0.1 ? 1 : 0) + "%";
}

function money(cents, currency) {
    const amount = (cents / 100).toLocaleString(Qt.locale(), "f", 2);
    return amount + " " + currency;
}

// Whole US cents from micro-dollars, rounded half up once for display.
function usdCents(micros) { return Math.floor((micros + 5000) / 10000); }

function usd(micros) {
    const cents = usdCents(micros);
    if (micros > 0 && cents === 0) return "< $0.01";
    return "$" + (cents / 100).toLocaleString(Qt.locale(), "f", 2);
}

// Estimated API cost: a true zero, a value, a low–high range, a lower bound ("≥") when some
// responses could not be fully priced, or "" when nothing could be priced.
function apiCost(cost) {
    if (!cost || cost.low_micros === null || cost.low_micros === undefined) return "";
    const low = usd(cost.low_micros);
    if (!cost.complete) return "≥ " + low;
    return usdCents(cost.low_micros) === usdCents(cost.high_micros) ? low : low + "–" + usd(cost.high_micros);
}

// The headline of the estimate: the amount alone, and whether it is a lower bound or a range.
function costHeadline(cost) {
    const text = apiCost(cost);
    if (text === "") return {amount: "", kind: ""};
    if (text.startsWith("≥ ")) return {amount: text.slice(2), kind: "lower"};
    return {amount: text, kind: text.includes("–") ? "range" : ""};
}

// Published rate in USD per million tokens, from micro-dollars: $15, $0.30, $0.0625.
function rate(micros) {
    const dollars = micros / 1e6;
    if (Number.isInteger(dollars)) return "$" + dollars;
    const text = dollars.toFixed(6).replace(/0+$/, "");
    return "$" + (text.split(".")[1].length < 2 ? dollars.toFixed(2) : text);
}

// Bill VAT in cents: "added" puts the rate on top of the entered price, "included" takes it out
// of an entered amount that already contains it. Rounded half up to whole cents.
function vat(cents, mode, basisPoints) {
    if (cents < 0 || !mode) return {base: cents, tax: 0, total: cents};
    if (mode === "added") {
        const tax = Math.floor((2 * cents * basisPoints + 10000) / 20000);
        return {base: cents, tax: tax, total: cents + tax};
    }
    const tax = Math.floor((2 * cents * basisPoints + 10000 + basisPoints) / (2 * (10000 + basisPoints)));
    return {base: cents - tax, tax: tax, total: cents};
}

function validDate(text) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(text)) return false;
    const date = new Date(text + "T00:00:00Z");
    return !isNaN(date) && date.toISOString().slice(0, 10) === text;
}

// Parses "12.50" or "12,50" into cents; returns -1 when invalid.
function cents(text) {
    const value = String(text).trim().replace(",", ".");
    if (!/^\d{1,10}(\.\d{1,2})?$/.test(value)) return -1;
    const [whole, fraction = ""] = value.split(".");
    return Number(whole) * 100 + Number((fraction + "00").slice(0, 2));
}

// ===== Dates =====
function parseKey(key) {
    if (!validDate(key)) return null;
    const [year, month, day] = key.split("-").map(Number);
    return new Date(year, month - 1, day, 12);
}

function keyOf(date) {
    const pad = value => String(value).padStart(2, "0");
    return date.getFullYear() + "-" + pad(date.getMonth() + 1) + "-" + pad(date.getDate());
}

function shiftDays(key, days) {
    const date = parseKey(key);
    if (!date) return "";
    date.setDate(date.getDate() + days);
    return keyOf(date);
}

// Last day of a billing cycle that starts on `key` and lasts `months`: the day before the next cycle,
// which renews on the same day of the month or the month's last day (Jan 31 renews Feb 28, so ends Feb 27).
// Dec 1 + 1 month ends Dec 31; consecutive cycles never overlap.
function cycleEnd(key, months) {
    const date = parseKey(key);
    if (!date) return "";
    const day = date.getDate();
    const next = new Date(date.getFullYear(), date.getMonth() + months, 1, 12);
    const length = new Date(next.getFullYear(), next.getMonth() + 1, 0, 12).getDate();
    next.setDate(Math.min(day, length));
    next.setDate(next.getDate() - 1);
    return keyOf(next);
}

function monthStart(key) { return key.slice(0, 8) + "01"; }
function monthEnd(key) {
    const date = parseKey(monthStart(key));
    return date ? keyOf(new Date(date.getFullYear(), date.getMonth() + 1, 0, 12)) : "";
}

// "8 Dec 2026"; the year is left out when `sameYearAs` shares it.
function dateLabel(key, sameYearAs) {
    const date = parseKey(key);
    if (!date) return key ?? "";
    const format = sameYearAs && sameYearAs.slice(0, 4) === key.slice(0, 4) ? "d MMM" : "d MMM yyyy";
    return date.toLocaleDateString(Qt.locale(), format);
}

// "1 – 31 Dec 2026" style ranges stay short; an open end reads `openText`.
function rangeLabel(start, end, openText) {
    if (!end) return dateLabel(start) + " – " + openText;
    if (start === end) return dateLabel(start);
    return dateLabel(start, end) + " – " + dateLabel(end);
}

// Whole days a range covers, counting both ends; an open range runs to `today`.
function dayCount(start, end, today) {
    const first = parseKey(start), last = parseKey(end || today);
    if (!first || !last) return 0;
    return Math.max(0, Math.round((last - first) / 86400000) + 1);
}

function dateRange(start, end) {
    return end ? (start === end ? start : start + " – " + end) : start + " –";
}

// Neutral comparison colours: more use is amber, less use is blue, neither is good or bad.

// Adds the fields the shared chart reads; a null value is a gap (no history yet), not zero.
function chartBuckets(points, metric) {
    return (points ?? []).map(point => Object.assign({}, point, {
        seconds: point[metric] ?? 0,
        observed_days: point[metric] === null || point[metric] === undefined ? 0 : 1,
        day: point.date.length === 7 ? point.date + "-01" : point.date.slice(0, 10)
    }));
}

function aggregation(points, kind) {
    if (kind === "day") return "Hourly";
    if ((points ?? []).some(point => point.date.length === 7)) return "Monthly";
    if ((points ?? []).some(point => /^\d{4}$/.test(point.label))) return "Yearly";
    return "Daily";
}
