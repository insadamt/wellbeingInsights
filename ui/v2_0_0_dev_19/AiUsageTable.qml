// Tokens by type in one table: count, share, published rate (model detail) and estimated API cost per
// type, with the total cost as a bound or range. Why a cost is a range, unpriced models, calculated
// history and unreported categories sit behind the title's info icon and row flags, never as prose.
// Unreported tokens read "Not reported", never zero. Costs come from ai_pricing.py; the split by
// type uses the lower end of a range.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

DCard {
    id: root
    objectName: "aiTokenBreakdown"
    property var tokens: null
    property var derived: null
    property var cost: null
    property var rates: null
    property bool codexIncluded: false
    readonly property real low: cost?.low_micros ?? 0
    readonly property string costText: cost === null ? "" : (Ai.apiCost(cost) || tr("Not available"))
    readonly property var firstTier: rates?.tiers?.[0]?.rates ?? null
    readonly property var types: [
        {id: "input", label: "Input", shade: 1, rate: "input"},
        {id: "cache_read", label: "Cache reads", shade: 0.62, rate: "cache_read"},
        {id: "cache_write", label: "Cache writes", shade: 0.38, rate: "write_low"},
        {id: "output", label: "Output", shade: 0.2, rate: "output"}
    ]
    readonly property string rateSummary: firstTier === null ? "" : tr("Rates per 1M tokens") + ": " + tr("input") + " " + Ai.rate(firstTier.input)
        + " · " + tr("cache reads") + " " + Ai.rate(firstTier.cache_read) + " · " + tr("cache writes") + " " + writeRate()
        + " · " + tr("output") + " " + Ai.rate(firstTier.output)
    readonly property string basis: cost === null ? "" : tr("API cost at pay-as-you-go rates of") + " " + Ai.dateLabel(cost.snapshot ?? "") + ", " + tr("not a bill")
    readonly property var notes: {
        const lines = [];
        if (cost === null) return lines;
        lines.push(basis);
        if (cost.ranges.some(reason => reason.endsWith("_cache_write_duration")))
            lines.push(tr("Range: cache-write duration is not logged"));
        if (cost.ranges.includes("context_tier"))
            lines.push(tr("Range: calculated records may span prompt-size rates"));
        if (cost.partial > 0)
            lines.push(Ai.count(cost.partial) + " " + tr(cost.partial_reasons.includes("tokens_not_reported")
                ? "responses miss token counts; only reported tokens are priced"
                : "responses have no cache-write count; their input is priced at the input rate"));
        if (cost.unpriced > 0)
            lines.push(tr(cost.unpriced_models.every(item => item.reason === "prompt_beyond_published_rates")
                          ? "Not priced (prompt size beyond published rates)" : "Not priced (no published rate)") + ": "
                + cost.unpriced_models.map(item => item.model ?? "unknown").join(", ")
                + (cost.unpriced_model_count > cost.unpriced_models.length ? ", …" : "") + " – "
                + Ai.count(cost.unpriced) + " " + tr("responses") + ", "
                + Ai.percent(cost.tokens > 0 ? cost.unpriced_tokens / cost.tokens : 0) + " " + tr("of tokens"));
        if ((cost.high_micros ?? low) !== low && low > 0)
            lines.push(tr("Cost by type splits the lower end of the range"));
        const next = rates?.tiers?.[1];
        if (next)
            lines.push((next.rates ? tr("Higher rates for prompts over") : tr("No published rate for prompts over")) + " " + Ai.tokens(rates.tiers[0].up_to));
        return lines;
    }
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: table.implicitHeight + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function writeRate() {
        return Ai.rate(firstTier.write_low) + (firstTier.write_high !== firstTier.write_low ? "–" + Ai.rate(firstTier.write_high) : "");
    }
    function flagFor(type) {
        const calculated = derived?.[type.id] ?? 0;
        if (calculated > 0)
            return {icon: "calculate", objectName: "aiCalculatedFlag", tip: tr("Includes") + " " + Ai.tokens(calculated) + " " + tr("calculated from older logs")};
        if (type.id === "cache_write" && codexIncluded && tokens?.cache_write != null)
            return {icon: "info", objectName: "aiCacheWriteNote", tip: tr("Claude Code only; Codex does not report cache writes")};
        return undefined;
    }

    DataTable {
        id: table
        width: parent.width
        title: root.tr("Tokens")
        notes: root.notes
        columns: [{label: ""}, {label: root.tr("Tokens"), width: 5.5},
                  {label: root.tr("Share"), width: 4.5, priority: 2}]
            .concat(root.firstTier === null ? [] : [{label: root.tr("Rate / 1M"), width: 7, priority: 3}])
            .concat(root.cost === null ? [] : [{label: root.tr("API cost"), width: 8.5, priority: 1}])
        rows: root.types.map(type => {
            const value = root.tokens?.[type.id] ?? null;
            const part = root.low > 0 ? root.cost?.parts_micros?.[type.id] ?? null : null;
            return {
                objectName: "aiTokenRow_" + type.id, shade: type.shade, flag: root.flagFor(type),
                cells: [root.tr(type.label), value === null ? root.tr("Not reported") : Ai.tokens(value),
                        value === null || !(root.tokens?.total > 0) ? "" : Ai.percent(value / root.tokens.total)]
                    .concat(root.firstTier === null ? [] : [type.id === "cache_write" ? root.writeRate() : Ai.rate(root.firstTier[type.rate])])
                    .concat(root.cost === null ? [] : [part === null || part === 0 ? "—" : Ai.usd(part)])
            };
        })
        total: ({
            objectName: "aiTokenTotal",
            cells: [root.tr("Total"), Ai.tokens(root.tokens?.total), ""]
                .concat(root.firstTier === null ? [] : [""])
                .concat(root.cost === null ? [] : [Ai.apiCost(root.cost) || "—"])
        })
    }
}
