# Digital Wellbeing Insights

A DMS plugin for permanent screen-time history, app identities, period statistics, and explicitly approved app combinations. It depends on **DMS 2.1.2+**, its Digital Wellbeing tracking service, and **Python 3.10+ with standard-library SQLite**. DMS hosts the dashboard and desktop window and must remain running. The plugin makes no network requests or telemetry submissions.

Live smoke-tested on **Hyprland and Sway** with DMS 2.1.2 on Arch Linux. The Python archive, Quickshell integration, and offscreen UI suites also passed on Debian 13. There is no Arch-specific runtime requirement: use a Linux distribution with working DMS 2.1.2+ and Python 3.10+ with SQLite. Other compositors have not been verified.

## Install and enable

Once the plugin is listed in the [DMS plugin directory](https://plugins.duxlabs.dev/), open **DMS Settings → Plugins → Browse**, search for **Digital Wellbeing Insights**, and install it. You can also run `dms plugins install wellbeingInsights`. Python 3.10 or newer with `sqlite3` must be available to DMS as `python3`.

For a manual install, run this from the source checkout:

```bash
python3 install.py
```

The installer stages runtime files under `$XDG_CONFIG_HOME/dms/plugins/wellbeingInsights` and moves the previous installation into a hidden rollback directory. It installs **Digital Wellbeing** in your app launcher. `--destination /absolute/plugin/path` changes the plugin destination; `--no-launcher` skips the launcher entry.

The app launcher entry is only created by the manual installer. A registry install can open the full window from the dashboard tab, the overview card, or `dms ipc call wellbeing-insights open`. Use DMS to update a registry install.

1. Enable **Track screen time** in DMS Settings → Digital Wellbeing.
2. Enable **Digital Wellbeing Insights** in Settings → Plugins.
3. In Dashboard → Tabs, hide the original `wellbeing` tab and keep `plugin_wellbeingInsights` enabled.
4. Replace the original overview screen-time card with the plugin's Screen time card.

Tracking, app limits, and notifications remain owned by DMS. Existing built-in shortcuts retain their original targets. The enhanced dashboard can be opened explicitly:

```bash
dms ipc call dash open plugin_wellbeingInsights
```

## Compact dashboard and full window

The **dashboard tab** shows today's total, the automatic delta against yesterday, and a scrollable list of apps used today. Use **Open insights** to open the full window, or select an app to open its Today statistics.

In **Insights** or **Apps**, use **Search apps** or Ctrl+F. You can type part of a name or source ID, use several words in any order, and omit accents. Insights searches the selected period. Apps searches the full archive, including original names and IDs of combined apps.

The **overview card** is smaller, adapts its number of app rows to available height, and opens the full window.

The **desktop window** has three persistent destinations: **Insights**, **Apps**, and **Archive**. Wide windows use a DMS navigation rail; narrow windows use labeled horizontal navigation. Each destination keeps its state during the visit, and the window title is shown once. Period/calendar controls appear only in their relevant context. General opening starts on **Today**, resetting calendar drafts, search, scroll position, and detail selection. An app-specific opening also selects Today and that app. Minimize/restore retains the current view.

Only Today data is kept warm. The full window is created on demand and its UI is released after closing, trading some opening speed for lower retained resources. Minimized windows retain their state with chart rendering inactive. Closing any view leaves background archiving running.

```bash
dms ipc call wellbeing-insights open
dms ipc call wellbeing-insights openApp APP_ID
dms ipc call wellbeing-insights close
dms ipc call wellbeing-insights toggle
dms ipc call wellbeing-insights status
```

The window is independent of the dashboard popup and remains hosted by DMS. The process monitor's total for the DMS UI process includes the rest of the shell.

## Periods, calendar, and comparisons

Use **Day, Week, Month, Year, Custom, All time** in the full window. The date button shows the selected range and opens the calendar. The arrows browse periods. **Today** or **Current** jumps to the current period. The calendar follows DMS's first weekday and disables future dates. Custom ranges show two months where space permits. Pick a start and an end. Picking a date before the start begins a new range.

Calendar changes remain drafts until **Apply**. Cancel/Escape restores the current selection and returns focus to the calendar action. Arrow keys navigate days, Page Up/Down changes months, and **Type dates** reveals ISO `YYYY-MM-DD` fields. Invalid input leaves the current selection intact. Reopening starts a fresh Today visit; period choices are not saved.

Day/Week/Month/Year compare against the **whole previous calendar period**. Custom compares with the immediately preceding range of the same number of days. Current accumulated usage is compared with the whole baseline even when the current period is unfinished. No partial-period messages or badges are shown.

Comparisons use recorded totals whenever both periods have at least one observed day. Known-zero baselines show a time delta and `—` percentage; missing baseline records show **No comparison**, explained on hover/focus. All Time omits comparison badges. Per-app comparisons include apps used only in the previous period. Daily averages use elapsed calendar days for ongoing periods and full calendar days for completed periods.

Delta tags separate the time difference from a tonal percentage segment, use direction icons, wrap whole values, and retain full-value/coverage tooltips.

**Day hides the chart.** Longer periods include statistics and a rounded monotone trend that preserves unknown/future gaps and observed zeros. Hover/focus inspects the curve; arrows select recorded points; click/Enter opens the selected day/month. Week/Month/Year fit the available width; longer Custom/All Time charts use monthly buckets above 92 days and support horizontal navigation.

Wheel/touchpad scrolling over charts moves the page; horizontal gestures or Shift+wheel move a long timeline. Chart image buffers cover the viewport rather than the entire history. Cursor animation moves scene-graph markers without repainting the chart image. Motion follows DMS reduced-motion settings.

App lists fetch 50-row pages and retain at most three pages. Search covers saved names and original IDs, including previous-period-only apps. App details open as a full content page at every window size, with Back to return. Returning preserves search, position, and period during the visit.

## Permanent app identity and combinations

Each distinct DMS app ID gets a stable internal identity. Reusing the same ID after reinstalling continues its history. Different IDs always begin separately, including native, Flatpak, and AppImage variants.

The app catalog preserves last valid display names, original source IDs, available installation metadata, and actual copied icon files. Removing an app or its desktop entry does not erase captured metadata. Missing/generic metadata does not overwrite a saved name/icon. Capture runs on activation, new source IDs, and relevant desktop/icon changes, rather than rescanning every import.

Open **Apps** and select a catalog row to view its statistics. **Back to apps** or Escape returns to the same search and scroll position. **All apps** includes archived and uninstalled entries. Use **Select apps to combine** to show checkboxes. From app details, **Combine with another app** starts selection with that app checked.

**Suggested combinations never merge automatically.** Suggestions explain shared AppStream/desktop IDs or matching installed names; Stable/Beta/development editions remain separate. Dismiss unwanted suggestions or select apps manually. Similar names are evidence to review, not proof of identity.

1. Select two or more apps and choose **Review selection**, or choose **Review** on a suggestion.
2. Review combined selected-period and All Time usage and the original IDs/sources.
3. Choose a display name and select one of the archived icons, where available. Each icon shows its app name and source IDs.
4. Confirm **Combine apps**.

All historical and future usage for the approved IDs is combined. Original daily records and reset counters remain intact. A new, different ID still needs approval even if related IDs were previously combined. Preview confirmation checks that the selected groups have not changed in the meantime.

In **Apps → Merged groups**, select a group to review its members and the names and source IDs that unmerging will restore. Confirm **Unmerge group** to restore those identities and their usage, including usage recorded since merging. Unrelated groups can be unmerged independently; nested combinations are restored one level at a time. Combined peak days and active-day counts are calculated from the combined daily records.

## Archive, snapshots, and data controls

The archive lives at `$XDG_STATE_HOME/dms/plugins/wellbeingInsights/archive.sqlite3`, normally `~/.local/state/dms/plugins/wellbeingInsights/archive.sqlite3`. Catalog icons live in the adjacent `icons/` directory. Plugin updates preserve this state. No records expire automatically.

The plugin reconciles up to 92 days at activation, reconnect, and after local midnight. The Today dashboard and its app list read live DMS totals without starting Python. While usage changes, the archive batches an incremental write at most once every 15 minutes in the background; explicit exports, backups, and app detail queries can flush a pending batch. Completed-period snapshots are updated separately from regular Today writes. The plugin never opens DMS's BoltDB. Daily source counters and reset offsets remain authoritative; indexed app-day records support efficient queries.

Completed weeks, months, and years have persistent overall/per-app snapshots containing totals, coverage, peaks, active days, and trend buckets. Equivalent requests reuse those snapshots. Changed days, merges, undo, and restoration invalidate affected results. Identical imports do not rewrite unchanged daily counters or rebuild analytics. Backfill registers up to 32 dates and builds one period per helper operation, with foreground requests taking priority.

Current weeks/months use bounded daily reads. Current years and longer All Time views compose completed rollups and unfinished portions. Custom ranges are calculated on demand. Snapshot caches are rebuildable and are excluded from backups.

Open **Archive** in the window, or plugin settings. A compact status row shows connection and last sync. **Backups** groups save and restore actions; **Export CSV** has its own period controls. **Save backup**, **Restore backup**, and **Export CSV** open the DMS file browser with a suggested filename and matching extension filter. Cancelling returns focus to the originating control. **Advanced** contains the archive location, absolute-path entry, and archive deletion.

CSV has its own period/calendar selection inside Archive, initially seeded from the current Insights selection. Editing it never navigates to or changes Insights. Results and errors appear beside their operation. A missing sync timestamp in a catalog response does not erase the last known successful sync.

The available actions are:

- **Save JSON backup:** version-2 JSON includes daily reset bookkeeping, catalog, identity mappings, merge history, dismissed suggestions, and icon assets. An existing destination is replaced atomically.
- **Restore JSON backup:** validates a separate candidate archive before replacement and first saves a complete recovery JSON backup. Version-1 backups remain accepted; their identities are reconstructed and available metadata can be captured again. Derived snapshots rebuild afterward.
- **Export selected period as CSV:** preserves `date,kind,app_id,seconds,observed` and appends `canonical_id,app_name`. App rows retain original source IDs/counters for auditability; canonical fields show approved grouping. Formula-like text is escaped. `observed=0` identifies uncertain coverage.
- **Clear plugin archive:** confirmation deletes usage, catalog, combinations, snapshots, and managed icons. DMS history and external/recovery backups are untouched. Earlier dates are excluded from reimport; today's usage can return on the next tracking sync.

The first helper operation upgrades schema 1 → 2 transactionally after saving a private `before-schema-2-*.sqlite3` recovery copy. A migration failure leaves schema 1 usable. Rolling back to an older plugin after successful migration requires restoring the matching earlier state, while preserving a copy of current state first.

## Limits

- Deleted DMS history cannot be recovered without backups; catch-up is limited to the source's 92-day retention.
- A source reset caught between imports is segmented without losing the last saved contribution. Activity lost before a reset snapshot, or a reset that catches up between imports, cannot be reconstructed exactly.
- Historical synthetic zeros do not prove tracking occurred. Observed dates do not prove uninterrupted tracking all day.
- Previously removed apps whose metadata was never captured may show a raw ID/generic icon. App metadata is based on available local desktop/AppStream information and may need manual review.
- Local PNG/SVG/WebP/JPEG/ICO/XPM icon files up to 1 MiB are preserved. Unresolved provider-only, missing, oversized, or unsupported icon assets use the live/generic fallback. Backups validate checksums and reject external/active SVG resources.
- DMS already combines applications that report the same raw ID; this plugin cannot separate historical usage that the upstream aggregate has already collapsed.
- Hourly timelines, website activity, and individual sessions remain unavailable.

## Verification

```bash
python3 -m unittest discover -s tests -v
QT_QPA_PLATFORM=offscreen qmltestrunner -input tests -o -,txt
python3 tests/check_bridge.py
python3 tests/check_startup_ui.py --dms-source /path/to/dms/quickshell --common-source /path/to/dux-qml-common
python3 tests/check_resources.py --dms-source /path/to/dms/quickshell --common-source /path/to/dux-qml-common
qmllint --ignore-settings -W 0 -I "$DMS_QML_IMPORT_PATH" ./*.qml ./ui/v1_0_11/*.qml
```

These checks use temporary archives and source-only DMS contracts. They do not load the live shell or use browser/screenshot automation. The resource check performs 100 window open/close cycles and ten imports, reporting RSS/PSS and first/repeated frame timings. Source-only font/service fixtures and offscreen software rendering differ from a live desktop.

Measured offscreen results for 0.7.0: repeated dashboard frame median **13 ms** (previously 44 ms); full-window repeated frame median **58 ms** (previously 17 ms with preloading). Over cycles 20–100, RSS moved from **121,516 to 120,524 KiB**, with no monotonic growth in that sample. Releasing the full UI deliberately trades reopening work for lower retained memory. These are isolated measurements; the whole DMS process remained busy even with the plugin disabled. See the architecture document for methods, first-open timings, and limits.

Version 0.8.1's navigation/resource regression ran 100 open/close cycles and ten imports: warm full-window frames had a **67 ms median**; sampled RSS ranged from **115,028 to 116,160 KiB**. These are short offscreen samples, not proof of a long-term live-shell plateau. UI integration additionally covers Apps-local inspection/back, catalog scroll/state preservation, returning to merge previews, independent Archive/settings export selection, picker routing and local backup feedback. File-picker/confirmation chrome is stubbed in that fixture; actual host dialogs still need the manual checks below.

## Manual acceptance checklist

- [ ] Switch all destinations; inspect an app in Apps and return with search, scroll, and selection preserved.
- [ ] Save/cancel DMS file dialogs, check local success/failure feedback, and edit CSV periods without changing Insights.
- [ ] Verify readable archive forms, stable sync timestamps, and explicit delete/restore confirmations.

- [ ] **Open insights** opens the full window. App rows open full-page app details.
- [ ] General opening starts on Today; minimize/restore preserves the view; closing releases the full UI.
- [ ] Names/icons survive uninstalling after capture; new source IDs remain separate until approved.
- [ ] Review or dismiss a suggestion. Select apps manually, choose between archived icons, and confirm the chosen icon persists. Review, cancel, and confirm unmerge.
- [ ] Check combined daily peaks, active days, shares, and whole-previous-period deltas.
- [ ] Verify snapshots update after late imports, resets, first-weekday changes, merge/undo, and restoration.
- [ ] Check long-history scrolling/inspection, app paging/search, themes, keyboard focus, and reduced motion.
- [ ] Back up/restore version-2 metadata/icons, restore a legacy backup, export CSV, and clear only an isolated archive.
- [ ] Check idle CPU and memory across repeated dashboard/window use with the process monitor closed.
- [ ] Confirm launcher behavior, background archiving, DMS limit settings/notifications, and offline saved history.

Implementation details and measured results are in [the architecture document](docs/architecture.md).
