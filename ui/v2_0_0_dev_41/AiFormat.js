// Formats AI Activity counts, token totals, estimated API cost, bill VAT and readable dates; missing
// or unreported values stay distinct from zero. Date keys are local YYYY-MM-DD strings.
.pragma library
.import "Comparison.js" as Comparison

const AGENTS = {codex: "Codex", claude: "Claude Code"};
const AGENT_ICONS = {codex: "terminal", claude: "smart_toy"};

function agentName(id) { return AGENTS[id] ?? id; }
function agentIcon(id) { return AGENT_ICONS[id] ?? "smart_toy"; }
// Bundled provider marks; an unknown agent falls back to its icon.
function agentLogo(id) { return id === "codex" ? "assets/codex.png" : id === "claude" ? "assets/claude.svg" : ""; }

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

// Bills whose days were recorded; use before the first log is unknown, so those bills say nothing about worth.
function coveredBills(account) { return (account?.bills ?? []).filter(bill => bill.usage); }
function billed(bills) {
    const sums = {};
    for (const bill of bills ?? []) sums[bill.currency] = (sums[bill.currency] ?? 0) + bill.amount_cents;
    return Object.keys(sums).sort().map(currency => money(sums[currency], currency)).join(" · ");
}
// What an account's use would have cost as a fraction of its covered bills; null unless every one is in USD like the
// estimate, so currencies are never mixed.
function valueShare(account) {
    const bills = coveredBills(account), low = account?.usage?.cost?.low_micros ?? null;
    const cents = bills.reduce((sum, bill) => sum + bill.amount_cents, 0);
    return low === null || cents === 0 || bills.some(bill => bill.currency !== "USD") ? null : low / 1e4 / cents;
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

// A small share keeps its first digit ("0.03%"), so it never reads as zero.
function percent(fraction) {
    const share = fraction * 100;
    return share.toLocaleString(Qt.locale(), "f", share <= 0 || share >= 10 ? 0 : Math.max(1, Comparison.decimals(share))) + "%";
}

// "$24.00" beside the dollar estimates; other currencies keep their code, which is never ambiguous.
function money(cents, currency) {
    const amount = (cents / 100).toLocaleString(Qt.locale(), "f", 2);
    return currency === "USD" ? "$" + amount : amount + " " + currency;
}

// Whole US cents from micro-dollars, rounded half up once for display.
function usdCents(micros) { return Math.floor((micros + 5000) / 10000); }

// Dollars and cents; less than a cent keeps its first digit instead ("$0.004").
function usd(micros) {
    if (micros > 0 && micros < 10000) return "$" + (micros / 1e6).toLocaleString(Qt.locale(), "f", Math.max(2, Comparison.decimals(micros / 1e6)));
    return "$" + (usdCents(micros) / 100).toLocaleString(Qt.locale(), "f", 2);
}

// Estimated API cost: a true zero, a value, a low–high range, or "" when nothing could be priced. What could not be
// priced is named by the note beside the figure (AiMeasures.costNotes), never by a sign in front of it.
function apiCost(cost) {
    if (!cost || cost.low_micros === null || cost.low_micros === undefined) return "";
    const low = usd(cost.low_micros), high = usd(cost.high_micros);
    return low === high ? low : low + "–" + high;
}

// The same estimate for a table cell: whole dollars from $100 up, so a range fits its column.
function costCell(cost) {
    if (!cost || cost.low_micros === null || cost.low_micros === undefined) return "—";
    const short = micros => micros >= 1e8 ? "$" + Math.round(micros / 1e6).toLocaleString(Qt.locale(), "f", 0) : usd(micros);
    const low = short(cost.low_micros), high = short(cost.high_micros);
    return low === high ? low : low + "–" + high.slice(1);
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
