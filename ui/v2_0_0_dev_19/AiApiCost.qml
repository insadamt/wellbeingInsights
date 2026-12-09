// Estimated API cost of the shown tokens: what they would cost at the dated, standard pay-as-you-go
// API rates, never a bill or subscription cost. The headline is the amount with a "Lower bound" or
// "Range" pill instead of symbols; below it, the cost by token type (same shades as the token card)
// and by agent show where it comes from. Why it is a bound or range, unpriced models and published
// rates sit behind "How it's estimated". Values come from ai_pricing.py; splits are of the low end.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

DCard {
    id: root
    objectName: "aiApiCost"
    property var cost: null
    property var rates: null
    property bool expanded: false
    readonly property string value: Ai.apiCost(cost)
    readonly property string display: value !== "" ? value : tr("Not available")
    readonly property var headline: Ai.costHeadline(cost)
    readonly property real low: cost?.low_micros ?? 0
    readonly property var firstTier: rates?.tiers?.[0]?.rates ?? null
    readonly property var buckets: [
        {id: "input", label: "Input", shade: 1},
        {id: "cache_read", label: "Cache reads", shade: 0.62},
        {id: "cache_write", label: "Cache writes", shade: 0.38},
        {id: "output", label: "Output", shade: 0.2}
    ]
    readonly property var parts: low > 0 && cost?.parts_micros ? buckets.filter(item => (cost.parts_micros[item.id] ?? 0) > 0) : []
    readonly property var agents: low > 0 ? Object.keys(cost?.agents_micros ?? {}).filter(id => cost.agents_micros[id] > 0) : []
    readonly property string hint: {
        if (!cost || value === "") return "";
        const missed = (cost.partial ?? 0) + (cost.unpriced ?? 0);
        if (headline.kind === "lower") return Ai.count(missed) + " " + tr(missed === 1 ? "response is not fully priced" : "responses are not fully priced");
        if (headline.kind === "range")
            return tr(cost.ranges.some(reason => reason.endsWith("_cache_write_duration"))
                      ? "Cache-write duration is not logged, so both rates are shown" : "Calculated records may span prompt-size rates");
        return "";
    }
    readonly property var notes: {
        if (!cost) return [];
        const lines = [];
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
        if (cost.derived > 0)
            lines.push(tr("Includes calculated") + " " + Ai.count(cost.derived) + " " + tr("responses"));
        if (headline.kind === "range" && root.parts.length > 0)
            lines.push(tr("Cost by type and agent splits the lower end of the range"));
        return lines;
    }
    color: Theme.surfaceContainerHigh
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: content.implicitHeight + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function share(micros) { return low > 0 ? micros / low : 0; }
    function tierNote() {
        const next = rates?.tiers?.[1];
        if (!next) return "";
        return (next.rates ? tr("Higher rates for prompts over") : tr("No published rate for prompts over")) + " " + Ai.tokens(rates.tiers[0].up_to);
    }

    Column {
        id: content
        width: parent.width
        spacing: Theme.spacingM

        // ===== Headline =====
        RowLayout {
            width: parent.width
            spacing: Theme.spacingS
            Rectangle {
                Layout.preferredWidth: 30; Layout.preferredHeight: 30
                radius: Math.min(Theme.cornerRadius, 8)
                color: Theme.withAlpha(Theme.primary, 0.14)
                DIcon { anchors.centerIn: parent; name: "payments"; size: Theme.iconSizeSmall; color: Theme.primary }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0
                StyledText { Layout.fillWidth: true; text: root.tr("Estimated API cost (USD)"); font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
                StyledText {
                    objectName: "aiApiCostBasis"
                    Layout.fillWidth: true
                    visible: root.cost !== null
                    text: root.tr("At pay-as-you-go API rates of") + " " + Ai.dateLabel(root.cost?.snapshot ?? "") + " · " + root.tr("not a bill")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }
            }
        }
        Column {
            width: parent.width
            spacing: Theme.spacingXS
            RowLayout {
                width: parent.width
                spacing: Theme.spacingS
                StyledText {
                    objectName: "aiApiCostValue"
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    text: root.headline.amount !== "" ? root.headline.amount : root.display
                    color: root.value !== "" ? Theme.surfaceText : Theme.surfaceVariantText
                    font.pixelSize: root.value !== "" ? Theme.fontSizeXXLarge : Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                    Accessible.name: root.display
                }
                AiPill {
                    objectName: "aiApiCostKind"
                    visible: root.headline.kind !== ""
                    iconName: root.headline.kind === "lower" ? "arrow_upward" : "unfold_more"
                    text: root.tr(root.headline.kind === "lower" ? "At least" : "Range")
                }
                Item { Layout.fillWidth: true }
            }
            StyledText {
                width: parent.width
                visible: root.hint !== ""
                text: root.hint
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
        }

        // ===== Where the cost comes from =====
        Column {
            objectName: "aiApiCostParts"
            width: parent.width
            visible: root.parts.length > 0
            spacing: Theme.spacingS
            Row {
                id: bar
                width: parent.width
                height: 7
                Repeater {
                    model: root.parts
                    Rectangle {
                        required property var modelData
                        width: bar.width * root.share(root.cost.parts_micros[modelData.id])
                        height: bar.height
                        color: Theme.withAlpha(Theme.surfaceText, modelData.shade)
                    }
                }
            }
            Grid {
                id: legend
                width: parent.width
                columns: width >= 360 ? 2 : 1
                columnSpacing: Theme.spacingL
                rowSpacing: Theme.spacingXS
                Repeater {
                    model: root.parts
                    RowLayout {
                        id: part
                        required property var modelData
                        readonly property real micros: root.cost.parts_micros[modelData.id]
                        width: (legend.width - (legend.columns - 1) * legend.columnSpacing) / legend.columns
                        spacing: Theme.spacingS
                        Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: Theme.withAlpha(Theme.surfaceText, part.modelData.shade) }
                        StyledText { Layout.fillWidth: true; Layout.minimumWidth: 0; text: root.tr(part.modelData.label); color: Theme.surfaceVariantText; elide: Text.ElideRight }
                        StyledText { text: Ai.usd(part.micros) }
                        StyledText {
                            Layout.preferredWidth: Theme.fontSizeMedium * 3
                            horizontalAlignment: Text.AlignRight
                            text: Ai.percent(root.share(part.micros))
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }
        Flow {
            objectName: "aiApiCostAgents"
            width: parent.width
            visible: root.agents.length > 1
            spacing: Theme.spacingXS
            Repeater {
                model: root.agents
                AiPill {
                    required property string modelData
                    iconName: Ai.agentIcon(modelData)
                    text: Ai.agentName(modelData) + "  " + Ai.usd(root.cost.agents_micros[modelData])
                }
            }
        }

        // ===== Published rates (model detail) =====
        Column {
            id: rateBlock
            objectName: "aiApiRates"
            readonly property string summary: root.firstTier === null ? "" : root.tr("Rates per 1M tokens") + ": " + root.tr("input") + " " + Ai.rate(root.firstTier.input)
                + " · " + root.tr("cache reads") + " " + Ai.rate(root.firstTier.cache_read) + " · " + root.tr("cache writes") + " "
                + Ai.rate(root.firstTier.write_low) + (root.firstTier.write_high !== root.firstTier.write_low ? "–" + Ai.rate(root.firstTier.write_high) : "")
                + " · " + root.tr("output") + " " + Ai.rate(root.firstTier.output)
            width: parent.width
            visible: root.firstTier !== null
            spacing: Theme.spacingXS
            StyledText { text: root.tr("Rates per 1M tokens"); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
            Flow {
                width: parent.width
                spacing: Theme.spacingXS
                Repeater {
                    model: root.firstTier === null ? [] : [
                        {label: "Input", value: Ai.rate(root.firstTier.input)},
                        {label: "Cache reads", value: Ai.rate(root.firstTier.cache_read)},
                        {label: "Cache writes", value: Ai.rate(root.firstTier.write_low)
                            + (root.firstTier.write_high !== root.firstTier.write_low ? "–" + Ai.rate(root.firstTier.write_high) : "")},
                        {label: "Output", value: Ai.rate(root.firstTier.output)}
                    ]
                    DDetailChip {
                        required property var modelData
                        label: root.tr(modelData.label)
                        value: modelData.value
                    }
                }
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                text: root.tierNote()
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
        }

        // ===== How it's estimated =====
        DButton {
            objectName: "aiApiCostDetails"
            visible: root.notes.length > 0
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            iconName: root.expanded ? "expand_less" : "info"
            text: root.tr(root.expanded ? "Hide details" : "How it's estimated")
            onClicked: root.expanded = !root.expanded
        }
        Column {
            objectName: "aiApiCostNote"
            readonly property string text: root.notes.join(" · ")
            width: parent.width
            visible: root.expanded && root.notes.length > 0
            spacing: Theme.spacingXS
            Repeater {
                model: root.notes
                RowLayout {
                    id: note
                    required property string modelData
                    width: parent.width
                    spacing: Theme.spacingS
                    DIcon { Layout.alignment: Qt.AlignTop; name: "info"; size: Theme.iconSizeSmall; color: Theme.surfaceVariantText }
                    StyledText {
                        Layout.fillWidth: true
                        text: note.modelData
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
