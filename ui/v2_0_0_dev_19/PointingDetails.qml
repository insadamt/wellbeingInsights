// Breaks down physical buttons and directional scrolling without changing the reporting scope.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var controller
    property var report
    property string period: "day"
    property bool showsTouchpad: false
    property bool showsMouse: true
    readonly property bool trackpadOnly: showsTouchpad && !showsMouse
    property bool dpiOpen: false
    property string hardware: ""
    property string selectedButton: "272"
    readonly property var settings: report?.settings ?? []
    readonly property var selected: settings.find(item => item.id === hardware) ?? settings[0]
    readonly property var buttonCodes: Array.from(new Set([
        ...Object.keys(report?.buttons ?? {}), ...Object.keys(report?.button_delta ?? {})
    ])).sort((a, b) => Number(a) - Number(b))
    readonly property real count: report?.metrics?.clicks ?? 0
    readonly property var directions: [
        {id: "up", label: "Up", icon: "arrow_upward"},
        {id: "down", label: "Down", icon: "arrow_downward"},
        {id: "left", label: "Left", icon: "arrow_back"},
        {id: "right", label: "Right", icon: "arrow_forward"}
    ]
    readonly property real maxScroll: Math.max(1, ...directions.map(dir => report?.metrics?.[dir.id] ?? 0))
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function number(value, decimals = 0) {
        return value == null ? "—" : Number(value).toLocaleString(Qt.locale(), "f", decimals);
    }
    function badge(entry) {
        return entry ? {seconds: entry.value, percent: entry.percent} : null;
    }
    function deltaText(entry, decimals = 0) {
        if (!entry) return "";
        return (entry.value > 0 ? "+" : entry.value < 0 ? "−" : "") + number(Math.abs(entry.value), decimals);
    }
    function buttonLabel(code) {
        const name = ({272: "Left", 273: "Right", 274: "Middle", 275: "Side", 276: "Extra",
            277: "Forward", 278: "Back", 279: "Task"})[code];
        return name ? tr(name) : tr("Button %1").arg(code);
    }
    function selectButton(code) { selectedButton = code; }
    function buttonShare(code) {
        return count ? Number(report?.buttons?.[code] ?? 0) / count : 0;
    }
    function percent(share) { return number(share * 100, 1) + "%"; }

    component TotalBadge: DeltaBadge {
        required property string metricKey
        property int decimals: 0
        readonly property var entry: root.report?.delta?.[metricKey]
        width: Math.min(singleLineWidth, parent.width)
        visible: root.period !== "all" && root.report?.metrics?.[metricKey] != null
        missingComparisonText: root.tr("No baseline")
        period: root.period
        delta: root.badge(entry)
        changeText: root.deltaText(entry, decimals)
    }

    component ClickStat: PointingBreakdownRow {
        id: row
        required property string code
        readonly property int clicks: root.report?.buttons?.[code] ?? 0
        readonly property var entry: root.report?.button_delta?.[code]
        label: root.buttonLabel(code)
        value: root.number(clicks)
        selectable: true
        selected: root.selectedButton === code
        share: root.buttonShare(code)
        shareText: root.percent(share)
        period: root.period
        delta: root.badge(entry)
        changeText: root.deltaText(entry)
        onClicked: root.selectButton(code)
    }

    component DetailCard: DCard {
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    }

    Grid {
        id: breakdown
        objectName: "digitalActivityPointingBreakdown"
        width: parent.width
        columns: !root.trackpadOnly && width >= 630 && buttonCard.visible && scrollCard.visible ? 2 : 1
        spacing: Theme.spacingM
        visible: root.report?.metrics?.clicks != null || root.report?.metrics?.scroll != null

        DetailCard {
            id: buttonCard
            objectName: "digitalActivityPointingButtons"
            visible: root.report?.metrics?.clicks != null
            width: (breakdown.width - (breakdown.columns - 1) * breakdown.spacing) / breakdown.columns
            implicitHeight: buttons.implicitHeight + 2 * pad
            Column {
                id: buttons
                width: parent.width
                spacing: Theme.spacingM
                Item {
                    width: parent.width
                    height: Math.max(clickTitle.implicitHeight, trackpadTotal.visible ? trackpadTotal.implicitHeight : 0)
                    StyledText {
                        id: clickTitle
                        width: parent.width - (trackpadTotal.visible ? trackpadTotal.width + Theme.spacingS : 0)
                        text: root.tr(root.trackpadOnly ? "Trackpad" : "Mouse buttons")
                        font.weight: Theme.fontWeightMedium
                        elide: Text.ElideRight
                    }
                    StyledText {
                        id: trackpadTotal
                        anchors.right: parent.right
                        visible: root.trackpadOnly
                        width: Math.min(implicitWidth, parent.width / 2)
                        text: root.tr("%1 clicks").arg(root.number(root.count))
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        elide: Text.ElideRight
                    }
                }
                TotalBadge {
                    objectName: "digitalActivityTrackpadTotalComparison"
                    visible: root.trackpadOnly && root.period !== "all" && root.report?.metrics?.clicks != null
                    anchors.right: parent.right
                    metricKey: "clicks"
                }
                PointingMouse {
                    visible: root.showsMouse
                    width: Math.min(parent.width, implicitWidth)
                    height: Math.min(implicitHeight, width * 1.12)
                    anchors.horizontalCenter: parent.horizontalCenter
                    selected: root.selectedButton
                    leftCount: root.number(root.report?.buttons?.["272"] ?? 0)
                    rightCount: root.number(root.report?.buttons?.["273"] ?? 0)
                    shareText: root.count ? root.number(100 * (root.report?.buttons?.[selected] ?? 0) / root.count, 1) + "%" : "—"
                    selectedLabel: root.tr("%1 click share").arg(root.buttonLabel(selected))
                    onButtonSelected: code => root.selectButton(code)
                }
                PointingTrackpad {
                    visible: root.trackpadOnly
                    width: Math.min(parent.width, implicitWidth)
                    height: implicitHeight
                    anchors.horizontalCenter: parent.horizontalCenter
                    clickCount: root.number(root.count)
                    leftCount: root.number(root.report?.buttons?.["272"] ?? 0)
                    rightCount: root.number(root.report?.buttons?.["273"] ?? 0)
                    selected: root.selectedButton
                    shareText: root.count ? root.percent(root.buttonShare(selected)) : "—"
                    selectionLabel: root.tr("%1 clicks").arg(root.buttonLabel(selected))
                    onButtonSelected: code => root.selectButton(code)
                }
                Grid {
                    id: padStats
                    visible: root.trackpadOnly
                    width: parent.width
                    columns: width >= 265 ? 2 : 1
                    spacing: Theme.spacingS
                    Repeater {
                        model: root.trackpadOnly ? Array.from(new Set(["272", "273", ...root.buttonCodes])) : []
                        DCard {
                            required property string modelData
                            width: (padStats.width - (padStats.columns - 1) * padStats.spacing) / padStats.columns
                            implicitHeight: trackStat.implicitHeight + 2 * pad
                            pad: Theme.spacingS
                            color: Theme.withAlpha(Theme.surfaceText, trackStat.selected ? 0.10 : 0.035)
                            border.width: Theme.outlineWidth
                            border.color: Theme.withAlpha(Theme.surfaceText, trackStat.selected ? 0.25 : 0.14)
                            ClickStat { id: trackStat; width: parent.width; code: modelData }
                        }
                    }
                }
                Repeater {
                    model: !root.trackpadOnly ? Array.from(new Set(["272", "273", ...root.buttonCodes,
                        ...(root.selectedButton === "274" ? ["274"] : [])])) : []
                    ClickStat {
                        required property string modelData
                        code: modelData
                        width: parent.width
                    }
                }
            }
        }

        DetailCard {
            id: scrollCard
            objectName: "digitalActivityPointingScroll"
            visible: root.report?.metrics?.scroll != null
            width: (breakdown.width - (breakdown.columns - 1) * breakdown.spacing) / breakdown.columns
            implicitHeight: scrolling.implicitHeight + 2 * pad
            Column {
                id: scrolling
                width: parent.width
                spacing: Theme.spacingM
                StyledText { text: root.tr("Scroll activity"); font.weight: Theme.fontWeightMedium }
                Column {
                    width: parent.width
                    spacing: Theme.spacingXS
                    StyledText {
                        objectName: "digitalActivityScrollTotal"
                        width: parent.width
                        text: root.number(root.report?.metrics?.scroll, 1)
                        font.pixelSize: Theme.fontSizeXXLarge
                        elide: Text.ElideRight
                    }
                    StyledText {
                        text: root.tr("Scroll steps")
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    TotalBadge {
                        objectName: "digitalActivityScrollTotalComparison"
                        metricKey: "scroll"
                        decimals: 1
                    }
                }
                PointingScrollWheel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width, implicitWidth)
                    height: Math.min(implicitHeight, width)
                    metrics: root.report?.metrics ?? ({})
                    maximum: root.maxScroll
                }
                Repeater {
                    model: root.directions
                    PointingBreakdownRow {
                        required property var modelData
                        readonly property var reading: root.report?.metrics?.[modelData.id]
                        readonly property var entry: root.report?.delta?.[modelData.id]
                        width: parent.width
                        label: root.tr(modelData.label)
                        iconName: modelData.icon
                        value: root.number(reading, 1)
                        share: (reading ?? 0) / root.maxScroll
                        period: root.period
                        delta: root.badge(entry)
                        changeText: root.deltaText(entry, 1)
                    }
                }
            }
        }
    }

    StyledText {
        width: parent.width
        visible: root.showsTouchpad
        text: root.tr("Touchpad scroll and contact distance are estimates.")
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
        wrapMode: Text.WordWrap
    }

    StyledText {
        width: parent.width
        visible: !!root.report?.distance_partial
        text: root.tr("Distance is available for some devices only")
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
        wrapMode: Text.WordWrap
    }

    DButton {
        visible: root.settings.length > 0
        iconName: "tune"
        text: root.tr("Mouse DPI")
        variant: root.dpiOpen ? "tonal" : "text"
        onClicked: root.dpiOpen = !root.dpiOpen
    }

    Loader {
        width: parent.width
        active: root.dpiOpen && !!root.selected
        sourceComponent: MouseDpi {
            controller: root.controller
            settings: root.settings
            selected: root.selected
            onHardwareSelected: identifier => root.hardware = identifier
        }
    }
}
