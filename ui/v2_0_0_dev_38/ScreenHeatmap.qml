// Where on a display things happen: clicks, movement or time in a 12 by 8 grid, drawn in the panel's own shape.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Measure.js" as Measure

Column {
    id: root
    objectName: "digitalActivityScreenHeatmap"
    property var screens: []
    property string screenId: ""
    property var grid: ({})
    property string measure: "click"
    property int marked: -1
    readonly property var screen: screens.find(item => item.id === screenId) ?? null
    readonly property var values: grid?.[measure] ?? []
    readonly property real peak: Math.max(0, ...values)
    readonly property real total: values.reduce((sum, value) => sum + value, 0)
    readonly property real aspect: screen?.width && screen?.height ? Math.max(0.5, Math.min(3.6, screen.width / screen.height)) : 16 / 9
    signal screenRequested(string id)
    visible: screen !== null
    spacing: Theme.spacingL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function format(value) { return Measure.format(value, measure === "movement" ? "px" : measure === "presence" ? "time" : ""); }
    readonly property var specifications: {
        if (!screen) return [];
        const turns = ["Normal", "90°", "180°", "270°", "Flipped", "Flipped 90°", "Flipped 180°", "Flipped 270°"];
        const rows = [];
        if (screen.width && screen.height) rows.push({label: tr("Resolution"), value: screen.width + " × " + screen.height});
        if (screen.refresh) rows.push({label: tr("Refresh rate"), value: Number(screen.refresh).toLocaleString(Qt.locale(), "f", 0) + " Hz"});
        if (screen.mm_width && screen.mm_height) rows.push({label: tr("Size"), value: (Math.hypot(screen.mm_width, screen.mm_height) / 25.4).toLocaleString(Qt.locale(), "f", 1) + "″"});
        if (screen.scale && screen.geometry_observed) rows.push({label: tr("Scale"), value: Math.round(screen.scale * 100) + "%"});
        if (screen.geometry_observed && screen.transform) rows.push({label: tr("Orientation"), value: tr(turns[screen.transform])});
        rows.push({label: tr("Connection"), value: [screen.connector, screen.status === "connected" ? tr("connected") : screen.status === "disconnected" ? tr("not connected") : ""].filter(part => part).join(", ")});
        return rows;
    }

    SectionTitle {
        width: parent.width
        title: root.width > Theme.fontSizeMedium * 42 ? root.tr("Where on the screen") : root.tr("Where")
        Caption {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.marked >= 0 && root.width > Theme.fontSizeMedium * 40
            text: root.marked < 0 ? "" : root.format(root.values[root.marked] ?? 0) + (root.total > 0 ? "   " + ((root.values[root.marked] ?? 0) / root.total * 100).toLocaleString(Qt.locale(), "f", 1) + "%" : "")
            color: Theme.surfaceText
            font.features: ({tnum: 1})
        }
        FilterMenu {
            visible: root.screens.length > 1
            label: root.tr("Screen")
            filters: false
            options: root.screens.map(screen => ({value: screen.id, label: screen.label || screen.name}))
            value: root.screenId
            onChosen: value => root.screenRequested(value)
        }
        SegmentedControl {
            objectName: "digitalActivityHeatmapMetric"
            segmentPadding: Theme.spacingS + 2
            options: [{value: "click", label: root.tr("Clicks")}, {value: "movement", label: root.tr("Movement")}, {value: "presence", label: root.tr("Time")}]
            value: root.measure
            onChosen: value => root.measure = value
        }
    }
    Row {
        width: parent.width
        spacing: Theme.spacingXL * 2
        Item {
            id: monitor
            objectName: "digitalActivityScreenMonitor"
            readonly property bool beside: root.width >= Theme.fontSizeMedium * 46
            width: beside ? Math.min(root.width * 0.62, 280 * root.aspect) : root.width
            height: width / root.aspect
            Rectangle { anchors.fill: parent; radius: 8; color: Theme.withAlpha(Theme.surfaceText, 0.03); border.width: Theme.outlineWidth; border.color: Theme.withAlpha(Theme.surfaceText, 0.3) }
            Grid {
                id: cells
                // A place on the screen stays where it is in every language.
                LayoutMirroring.enabled: false
                objectName: "digitalActivityScreenHeatmapCells"
                anchors.fill: parent
                anchors.margins: 6
                columns: 12
                spacing: 2
                activeFocusOnTab: root.peak > 0
                Accessible.role: Accessible.Chart
                Accessible.name: root.marked >= 0 ? root.tr("Row %1, column %2").arg(Math.floor(root.marked / 12) + 1).arg(root.marked % 12 + 1) + ", " + root.format(root.values[root.marked] ?? 0) : root.tr("Where on the screen")
                onActiveFocusChanged: root.marked = activeFocus ? Math.max(0, root.marked) : -1
                Keys.onLeftPressed: root.marked = Math.max(0, root.marked - 1)
                Keys.onRightPressed: root.marked = Math.min(95, root.marked + 1)
                Keys.onUpPressed: root.marked = Math.max(0, root.marked - 12)
                Keys.onDownPressed: root.marked = Math.min(95, root.marked + 12)
                Repeater {
                    model: 96
                    Rectangle {
                        required property int index
                        readonly property real amount: root.values[index] ?? 0
                        width: (cells.width - 22) / 12
                        height: (cells.height - 14) / 8
                        radius: 3
                        color: Theme.withAlpha(Theme.surfaceText, amount > 0 ? 0.12 + 0.82 * Math.sqrt(amount / root.peak) : 0.03)
                        border.width: root.marked === index ? 2 : 0
                        border.color: Theme.primary
                        Behavior on color { enabled: !DCommon.Style.reduceMotion; ColorAnimation { duration: Theme.mediumDuration } }
                    }
                }
            }
            MouseArea {
                anchors.fill: cells
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onPositionChanged: mouse => root.marked = Math.min(7, Math.floor(mouse.y / height * 8)) * 12 + Math.min(11, Math.floor(mouse.x / width * 12))
                onExited: root.marked = -1
            }
            Caption { anchors.centerIn: parent; visible: root.peak === 0; text: root.tr("Nothing recorded in this period") }
        }
        FigureTable { visible: monitor.beside; width: root.width - monitor.width - parent.spacing; widest: 1; fair: false; figures: root.specifications }
    }
    FigureTable { visible: !monitor.beside; width: parent.width; fair: false; figures: root.specifications }
}
