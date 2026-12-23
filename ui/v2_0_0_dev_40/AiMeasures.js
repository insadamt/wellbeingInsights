// The five AI measures: their labels, chart formatting and how a report stores them.
.pragma library
.import "AiFormat.js" as Ai

const MEASURES = [{id: "tokens", label: "Tokens"}, {id: "cost", label: "API cost"}, {id: "responses", label: "Responses"}, {id: "prompts", label: "Prompts"}, {id: "sessions", label: "Sessions"}];

function amount(current, id) { return id === "tokens" ? current?.tokens?.total ?? null : id === "cost" ? current?.cost?.low_micros ?? null : current?.[id] ?? null; }
// A range in the hundreds loses its cents, or it would run into the figure beside it.
function cost(value) { const text = Ai.apiCost(value); return text.length > 12 ? Ai.costCell(value) : text || "—"; }
function text(current, id) { return id === "cost" ? cost(current?.cost) : id === "tokens" ? Ai.tokens(current?.tokens?.total) : Ai.count(current?.[id]); }
function exact(delta, id) { return id === "cost" ? Ai.costChange(delta) : Ai.change(delta, id === "tokens"); }
// What an estimate leaves out and why it is a range, one reason a line; empty when there is no estimate.
function costNotes(tr, cost, rates) {
    if (!cost) return [];
    const lines = [tr("What this would cost at pay-as-you-go API rates of %1. Not a bill.").arg(Ai.dateLabel(cost.snapshot ?? ""))];
    if (cost.ranges.some(reason => reason.endsWith("_cache_write_duration"))) lines.push(tr("A range, because logs do not say how long cache writes were kept."));
    if (cost.ranges.includes("context_tier")) lines.push(tr("A range, because older records may span two prompt-size rates."));
    if (cost.partial > 0) lines.push(tr(cost.partial_reasons.includes("tokens_not_reported") ? "%1 responses miss some token counts; only reported tokens are priced."
        : "%1 responses do not say how much was written to the cache; that input is priced at the input rate.").arg(Ai.count(cost.partial)));
    if (cost.unpriced > 0) lines.push(tr("Not priced: %1 (%2 responses, %3 of tokens).").arg(cost.unpriced_models.map(item => item.model ?? "unknown").join(", ") + (cost.unpriced_model_count > cost.unpriced_models.length ? ", …" : ""))
        .arg(Ai.count(cost.unpriced)).arg(Ai.percent(cost.tokens > 0 ? cost.unpriced_tokens / cost.tokens : 0)));
    const next = rates?.tiers?.[1];
    if (next) lines.push(tr(next.rates ? "Prompts over %1 have higher rates." : "Prompts over %1 have no published rate.").arg(Ai.tokens(rates.tiers[0].up_to)));
    return lines;
}
function format(value, id) { return Ai.measure(value, id); }
function tick(value, id) {
    if (id !== "cost") return id === "tokens" ? Ai.tokens(value).replace(/[.,]0+(?=[KMBT]$)/, "") : Ai.count(value);
    const dollars = value / 1e6;
    return "$" + dollars.toLocaleString(Qt.locale(), "f", dollars % 1 === 0 ? 0 : 2);
}
function previous(current, delta, id) {
    const now = amount(current, id);
    if (now === null || !delta || delta.seconds === null || delta.seconds === undefined) return "";
    return format(now - delta.seconds, id);
}
function trend(entries, id) {
    return (entries ?? []).map(entry => {
        const value = entry.values?.[id];
        return {start: entry.start, end: entry.end, observed: entry.observed, value: typeof value === "object" && value !== null ? value.total ?? 0 : value ?? 0};
    });
}
// With a noticeable part of the tokens unpriced, a change between two incomplete sums would look exact and mean nothing.
function unpricedShare(cost) { return cost?.tokens > 0 ? cost.unpriced_tokens / cost.tokens : 0; }
function figure(tr, report, id) {
    const unpriced = id === "cost" ? unpricedShare(report?.current?.cost) : 0;
    const delta = unpriced > 0.05 ? null : report?.deltas?.[id] ?? null;
    return {detail: unpriced > 0.05 ? tr("%1 not priced").arg(Ai.percent(unpriced)) : "", objectName: "aiMetric_" + id, label: tr(MEASURES.find(item => item.id === id).label), value: text(report?.current, id), delta: delta, exact: exact(delta, id), note: id === "cost" ? costNotes(tr, report?.current?.cost, null).join("\n") : ""};
}
