// Token categories of one filtered set; the estimated API cost of the same set is its own card
// (AiApiCost.qml) using the same shades. Unreported categories read "Not reported", never zero, and
// the part calculated from older running totals is shown apart from recorded tokens.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

DCard {
    id: root
    objectName: "aiTokenBreakdown"
    property var tokens: null
    property var derived: null
    property bool codexIncluded: false
    readonly property real total: tokens?.total ?? 0
    readonly property var rows: [
        {id: "input", label: "Input", shade: 1},
        {id: "cache_read", label: "Cache reads", shade: 0.62},
        {id: "cache_write", label: "Cache writes", shade: 0.38},
        {id: "output", label: "Output", shade: 0.2}
    ]
    readonly property color muted: Theme.surfaceVariantText
    color: Theme.surfaceContainerHigh
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: content.implicitHeight + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    Column {
        id: content
        width: parent.width
        spacing: Theme.spacingM
        RowLayout {
            width: parent.width
            StyledText { Layout.fillWidth: true; text: root.tr("Tokens"); color: Theme.surfaceText; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
            StyledText { text: Ai.tokens(root.tokens?.total); color: Theme.surfaceText }
        }
        Row {
            id: bar
            objectName: "aiTokenBar"
            width: parent.width
            height: 7
            clip: true
            Repeater {
                model: root.rows
                Rectangle {
                    required property var modelData
                    width: root.total > 0 ? bar.width * (root.tokens?.[modelData.id] ?? 0) / root.total : 0
                    height: bar.height
                    color: Theme.withAlpha(Theme.surfaceText, modelData.shade)
                }
            }
            Rectangle { visible: root.total <= 0; width: bar.width; height: bar.height; radius: height / 2; color: Theme.withAlpha(Theme.outline, 0.32) }
        }
        Repeater {
            model: root.rows
            RowLayout {
                id: row
                required property var modelData
                readonly property var value: root.tokens?.[modelData.id] ?? null
                readonly property real calculated: root.derived?.[modelData.id] ?? 0
                width: content.width
                spacing: Theme.spacingS
                Rectangle {
                    Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4
                    color: Theme.withAlpha(Theme.surfaceText, row.modelData.shade)
                }
                StyledText { Layout.fillWidth: true; Layout.minimumWidth: 0; text: root.tr(row.modelData.label); color: root.muted; elide: Text.ElideRight }
                StyledText {
                    visible: row.calculated > 0
                    text: root.tr("Calculated") + " " + Ai.tokens(row.calculated)
                    color: root.muted
                    font.pixelSize: Theme.fontSizeSmall
                }
                StyledText {
                    objectName: "aiTokenValue_" + row.modelData.id
                    text: row.value === null ? root.tr("Not reported") : Ai.tokens(row.value)
                    color: row.value === null ? root.muted : Theme.surfaceText
                }
                StyledText {
                    Layout.preferredWidth: Theme.fontSizeMedium * 3
                    horizontalAlignment: Text.AlignRight
                    text: row.value === null || root.total <= 0 ? "" : Ai.percent(row.value / root.total)
                    color: root.muted
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
        StyledText {
            objectName: "aiCacheWriteNote"
            width: parent.width
            visible: root.codexIncluded && root.tokens?.cache_write !== null && root.tokens?.cache_write !== undefined
            text: root.tr("Cache writes are from Claude Code only; Codex does not report them.")
            color: root.muted
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }
}
