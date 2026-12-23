// Tokens by type: count, share, published rate (for one model) and estimated API cost, with a total. What a cost
// leaves out, why it is a range, and what older logs did not report, sits behind one icon. Unreported tokens never read as zero.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "AiFormat.js" as Ai
import "AiMeasures.js" as Measures

Column {
    id: root
    objectName: "aiTokenBreakdown"
    property var tokens: null
    property var derived: null
    property var cost: null
    property var rates: null
    property bool codexIncluded: false
    readonly property real low: cost?.low_micros ?? 0
    readonly property var tier: rates?.tiers?.[0]?.rates ?? null
    readonly property var types: [{id: "input", label: "Input", rate: "input"}, {id: "cache_read", label: "Cache reads", rate: "cache_read"}, {id: "cache_write", label: "Cache writes", rate: "write_low"}, {id: "output", label: "Output", rate: "output"}]
    readonly property string notes: Measures.costNotes(tr, cost, rates).join("\n")
    spacing: Theme.spacingXS
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function rateOf(type) {
        if (type.id !== "cache_write") return Ai.rate(tier[type.rate]);
        return Ai.rate(tier.write_low) + (tier.write_high !== tier.write_low ? "–" + Ai.rate(tier.write_high) : "");
    }
    function noteOf(type) {
        const calculated = derived?.[type.id] ?? 0;
        if (calculated > 0) return tr("Includes %1 reconstructed from older logs").arg(Ai.tokens(calculated));
        return type.id === "cache_write" && codexIncluded && tokens?.cache_write != null ? tr("Claude Code only; Codex does not report cache writes") : "";
    }
    SectionTitle { width: parent.width; title: root.tr("Tokens by type"); note: root.notes; noteName: "digitalActivityTableNotes" }
    DataTable {
        width: parent.width
        columns: [{label: root.tr("Type"), sortable: false}, {label: root.tr("Tokens"), width: 6, sortable: false}, {label: root.tr("Share"), width: 4, priority: 2, sortable: false}]
            .concat(root.tier === null ? [] : [{label: root.tr("Rate per 1M"), width: 7.5, priority: 3, sortable: false}])
            .concat(root.cost === null ? [] : [{label: root.tr("API cost"), width: 8.5, priority: 1, sortable: false}])
        rows: root.types.map(type => {
            const value = root.tokens?.[type.id] ?? null, part = root.low > 0 ? root.cost?.parts_micros?.[type.id] ?? null : null;
            const most = root.cost?.parts_high_micros?.[type.id] ?? part;
            const share = value === null || !(root.tokens?.total > 0) ? null : value / root.tokens.total;
            return {id: type.id, objectName: "aiTokenRow_" + type.id, bar: share ?? 0, note: root.noteOf(type), noteIcon: (root.derived?.[type.id] ?? 0) > 0 ? "calculate" : "info", noteName: (root.derived?.[type.id] ?? 0) > 0 ? "aiCalculatedFlag" : "aiCacheWriteNote",
                cells: [root.tr(type.label), value === null ? {text: root.tr("Not reported"), dim: true} : Ai.tokens(value), {text: share === null ? "" : Ai.percent(share), dim: true}]
                    .concat(root.tier === null ? [] : [root.rateOf(type)]).concat(root.cost === null ? [] : [part === null || part === 0 ? "—" : Ai.costCell({low_micros: part, high_micros: most, complete: true})])};
        })
        total: ({objectName: "aiTokenTotal", cells: [root.tr("Total"), Ai.tokens(root.tokens?.total), ""].concat(root.tier === null ? [] : [""]).concat(root.cost === null ? [] : [Ai.costCell(root.cost)])})
    }
}
