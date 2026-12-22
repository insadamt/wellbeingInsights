// The reading of a page: one large figure with its honest comparison, and the supporting figures beside it.
// Figures roll to new values. While nothing has arrived yet, quiet blocks hold the same places.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison
import "Ink.js" as Ink

Item {
    id: root
    objectName: "digitalActivitySummaryBand"
    property string label: ""
    property string value: "—"
    property real number: 0
    property var delta: null
    property string exact: ""
    property string comparison: ""
    property var basis: null
    property string period: "day"
    property string note: ""
    property string leadName: ""
    // Supporting figures: {label, value, delta?, exact?, detail?, note?, objectName?}
    property var stats: []
    property bool loading: false
    readonly property bool fair: Comparison.hasPercent(basis, period)
    readonly property bool stacked: width < Theme.fontSizeMedium * 38
    // As many as fit, but never a single figure left alone on the last row.
    readonly property int columns: {
        const count = stats.length;
        for (let fit = Math.min(count, Math.floor(statArea.width / (Theme.fontSizeMedium * 8.4))); fit > 1; fit--)
            if (count % fit === 0 || count % fit >= fit - 1) return fit;
        return 1;
    }
    implicitHeight: stacked ? lead.height + (stats.length ? Theme.spacingL + statArea.height : 0) : Math.max(lead.height, statArea.height)
    Accessible.role: Accessible.Grouping
    Accessible.name: label + ", " + value + (comparison ? ", " + comparison : "")

    component Block: Rectangle { radius: 4; color: Theme.withAlpha(Theme.surfaceText, Ink.raised) }

    Column {
        id: lead
        objectName: root.leadName
        readonly property string value: root.value
        x: I18n.isRtl ? root.width - width : 0
        width: root.stacked || root.stats.length === 0 ? root.width : Math.max(Theme.fontSizeMedium * 17, Math.min(root.width * 0.46, Math.max(figure.implicitWidth, change.implicitWidth + comparisonText.implicitWidth + Theme.spacingS) + Theme.spacingXL))
        spacing: Theme.spacingXXS
        Row {
            anchors.left: parent.left
            spacing: Theme.spacingXS
            Caption { anchors.verticalCenter: parent.verticalCenter; text: root.label; font.pixelSize: Theme.fontSizeSmall + 1 }
            InfoHint { anchors.verticalCenter: parent.verticalCenter; visible: root.note !== ""; note: root.note }
        }
        Item {
            width: parent.width
            height: figure.implicitHeight
            RollingText {
                id: figure
                objectName: "digitalActivitySummaryValue"
                anchors.left: parent.left
                width: Math.min(implicitWidth, parent.width)
                height: implicitHeight
                visible: !root.loading
                text: root.value
                value: root.number
                pixelSize: Theme.fontSizeDisplay * 1.12
                color: Theme.surfaceText
            }
            Block { visible: root.loading; anchors.left: parent.left; y: parent.height * 0.18; width: Theme.fontSizeMedium * 10; height: parent.height * 0.62 }
        }
        Flow {
            width: parent.width
            spacing: Theme.spacingXS + 2
            // Decided from the data: children of a hidden parent report themselves hidden and would keep it that way.
            visible: !root.loading && (root.comparison !== "" || root.fair && root.delta?.percent != null)
            Change { id: change; visible: known && root.fair; delta: root.delta; exact: root.exact; pixelSize: Theme.fontSizeSmall + 1 }
            Caption { id: comparisonText; objectName: "digitalActivitySummaryComparison"; visible: text !== ""; text: root.comparison; font.pixelSize: Theme.fontSizeSmall + 1 }
        }
        Block { visible: root.loading; anchors.left: parent.left; width: Theme.fontSizeMedium * 13; height: Theme.fontSizeSmall }
    }

    Grid {
        id: statArea
        visible: root.stats.length > 0
        x: root.stacked || I18n.isRtl ? 0 : lead.width + Theme.spacingL
        y: root.stacked ? lead.height + Theme.spacingL : 0
        width: root.stacked ? root.width : Math.max(0, root.width - lead.width - Theme.spacingL)
        columns: root.columns
        columnSpacing: Theme.spacingL
        rowSpacing: Theme.spacingM
        readonly property real cellWidth: (width - (columns - 1) * columnSpacing) / columns
        Repeater {
            model: root.stats.length
            Column {
                id: cell
                required property int index
                readonly property var stat: root.stats[index] ?? ({})
                readonly property string value: stat.value ?? ""
                readonly property string label: stat.label ?? ""
                objectName: stat.objectName ?? ""
                width: statArea.cellWidth
                spacing: Theme.spacingXXS
                Accessible.role: Accessible.StaticText
                Accessible.name: label + ", " + value
                Row {
                    anchors.left: parent.left
                    spacing: Theme.spacingXS
                    Caption { width: Math.min(implicitWidth, cell.width - (hint.visible ? hint.width + parent.spacing : 0)); text: cell.label; font.pixelSize: Theme.fontSizeSmall + 1 }
                    InfoHint { id: hint; anchors.verticalCenter: parent.verticalCenter; visible: note !== ""; note: cell.stat.note ?? "" }
                }
                Item {
                    width: parent.width
                    height: statValue.implicitHeight
                    RollingText {
                        id: statValue
                        anchors.left: parent.left
                        width: Math.min(implicitWidth, parent.width)
                        height: implicitHeight
                        visible: !root.loading
                        text: cell.value
                        pixelSize: Theme.fontSizeLarge + 2
                    }
                    Block { visible: root.loading; anchors.left: parent.left; y: 3; width: Theme.fontSizeMedium * 4; height: parent.height - 6 }
                }
                Change { anchors.left: parent.left; visible: known && root.fair && !cell.stat.detail; delta: cell.stat.delta ?? null; exact: cell.stat.exact ?? "" }
                Caption { visible: text !== ""; width: parent.width; text: cell.stat.detail ?? "" }
            }
        }
    }
}
