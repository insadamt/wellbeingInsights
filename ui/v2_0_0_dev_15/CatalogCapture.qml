// Event-driven metadata capture in bounded batches; depends on desktop entries, theme resolution and the shared helper queue.
import QtQuick
import Quickshell
import qs.Common
import qs.Services

Item {
    id: root
    required property var controller
    property int generation: 0
    // DMS 2.1.2 publishes its icon map directly; newer versions expose an index revision.
    readonly property var iconIndex: "revision" in IconThemeService ? IconThemeService.revision : IconThemeService._iconPaths
    onIconIndexChanged: refresh()

    function refresh() { restart.restart(); }
    function consume(result, token) {
        if (token !== generation) return;
        const entries = result.sources.map(source => {
            const entry = DesktopEntries.heuristicLookup(Paths.moddedAppId(source.raw_id));
            return {raw_id: source.raw_id, name: entry?.name ?? "", desktop_id: entry?.id ?? "",
                    icon_path: Paths.getAppIcon(source.raw_id, entry)};
        });
        if (entries.length) controller.enqueue({operation: "catalog_update", entries: entries}, "catalogUpdate");
        if (result.more) controller.enqueue({operation: "catalog_sources", offset: result.offset + result.sources.length, capture_generation: generation}, "catalogSources");
    }
    Timer {
        id: restart
        interval: 150
        onTriggered: {
            root.generation++;
            root.controller.enqueue({operation: "catalog_sources", offset: 0, capture_generation: root.generation}, "catalogSources");
        }
    }
    Connections { target: DesktopEntries; function onApplicationsChanged() { root.refresh(); } }
    Connections {
        target: IconThemeService
        function onReadyChanged() { if (IconThemeService.ready) root.refresh(); }
        function onManagedThemeChanged() { root.refresh(); }
    }
}
