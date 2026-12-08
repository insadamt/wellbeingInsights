// Formats AI Activity counts and token totals; missing or unreported values stay distinct from zero.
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

function change(delta, compact) {
    if (!delta) return "";
    return (delta.seconds > 0 ? "+" : "") + (compact ? tokens(delta.seconds) : count(delta.seconds));
}

function percent(fraction) {
    return (fraction * 100).toLocaleString(Qt.locale(), "f", fraction > 0 && fraction < 0.1 ? 1 : 0) + "%";
}

function money(cents, currency) {
    const amount = (cents / 100).toLocaleString(Qt.locale(), "f", 2);
    return amount + " " + currency;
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

function dateRange(start, end) {
    return end ? (start === end ? start : start + " – " + end) : start + " –";
}

// Neutral comparison colours: more use is amber, less use is blue, neither is good or bad.
function increaseColor(dark) { return dark ? "#FFB74D" : "#9A5B00"; }
function decreaseColor(dark) { return dark ? "#64B5F6" : "#1565C0"; }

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
