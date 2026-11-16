# Digital Wellbeing Insights

A DMS plugin that keeps screen-time history permanently and adds period statistics and automatic deltas. It provides both a dashboard and a dedicated desktop window. It depends on **DMS 2.1.2 or newer**, its Digital Wellbeing backend, and **Python 3.10+ with sqlite3**. DMS must remain running to supply tracking and host the window.

## Install and enable

Run from this source directory:

```bash
python3 install.py
```

The installer copies only runtime files into `$XDG_CONFIG_HOME/dms/plugins/wellbeingInsights` (normally `~/.config/dms/plugins/wellbeingInsights`). Existing plugin files are moved to a hidden backup directory first. The usage archive lives elsewhere and is untouched by updates.

It also installs **Digital Wellbeing** in your app launcher, under `$XDG_DATA_HOME/applications/dms-wellbeing-insights.desktop` (normally `~/.local/share/applications/`). Pass `--no-launcher` to skip this entry.

1. In DMS Settings → Digital Wellbeing, enable **Track screen time**.
2. In Settings → Plugins, refresh the plugin list if needed and enable **Digital Wellbeing Insights**.
3. In Settings → Dashboard → Tabs, hide the original Digital Wellbeing tab and keep the plugin's Digital Wellbeing tab enabled. The plugin is identified by `plugin_wellbeingInsights`; the original is `wellbeing`.
4. Edit the overview grid, remove the original screen-time card, and add this plugin's Screen time card. A two-row card leaves room for the app summaries.
5. Use the plugin tab's settings action for DMS tracking and app limits. Plugin backup controls are under Settings → Plugins → Digital Wellbeing Insights.

Existing shortcuts that open `wellbeing` retain their original target. To open the enhanced tab explicitly:

```bash
dms ipc call dash open plugin_wellbeingInsights
```

If your DMS plugin directory differs, use `python3 install.py --destination /absolute/path/to/plugins/wellbeingInsights`.

## Dedicated desktop window

Open **Digital Wellbeing** from your app launcher or use the dashboard header's **Open Digital Wellbeing window** button. The window is resizable, has standard close/minimize/maximize controls, and keeps its own remembered period selection. Dashboard and window share the same permanent archive and one background writer. Closing the window leaves tracking and archiving running. Opening it again reuses the same window instance.

```bash
dms ipc call wellbeing-insights open
dms ipc call wellbeing-insights close
dms ipc call wellbeing-insights toggle
dms ipc call wellbeing-insights status
```

These commands require the plugin to be enabled. The window is separate from the dashboard popup and is still hosted by DMS. Disabling the plugin closes its window.

## Periods and automatic deltas

Use the Day, Week, Month, Year, Custom, and All time chips to change periods. Arrow buttons navigate previous/next periods; Today returns to the current period. The calendar button opens a date editor (`YYYY-MM-DD`); enter an anchor date and press Enter or Apply. Custom opens a two-date editor. Invalid dates leave the last valid selection intact. Dates and period headings follow your locale, and your selection is remembered.

Day/week/month/year compare against the **whole previous calendar period**, even while the selected period is unfinished. Custom ranges compare with the immediately preceding range of the same number of days. All time has no baseline. No partial-period badge or message is displayed.

Totals, daily averages, and app rows show compact changes such as **+55m · +8.5%** whenever both periods have recorded data, even when some dates are missing. Hover or focus a badge for recorded-day coverage and the full value. A known zero baseline shows a time delta and `—` for percentage. An absent baseline shows **No comparison**, with an explanatory tooltip. All Time omits comparison badges. Apps present only in the previous period remain in the list with negative deltas.

Daily averages divide by elapsed calendar days for an ongoing period and all days for a completed one. Months can differ in length, so compare averages as well as totals. **Day view hides the chart**, shows one prominent total, and summarizes the most-used app. Longer periods keep three statistic cards and a smooth rounded line chart. Week/Month/Year fit the panel; long Custom/All Time charts can scroll. Year charts use monthly buckets; custom/all-time charts switch to months above 92 days.

Hover or keyboard-focus the trend for a crosshair and exact date/duration. The inspection dot follows the actual curve continuously with theme-aware easing; it snaps across missing-data gaps rather than suggesting a connection. Reduced-motion mode removes the easing. Left/right arrows move through recorded points; clicking or pressing Enter opens the point's day/month. Unknown or future dates break the line, known zero values remain real zero points, and a lone observed value appears as a dot. The curve is bounded by real endpoint values, avoiding invented spikes. Supersampled rendering improves line edges on normal-sized charts, while cursor animations update only scene-graph markers rather than repainting the chart image.

Mouse-wheel and vertical touchpad input over the chart scroll the page. Horizontal touchpad input and Shift+wheel navigate long Custom/All Time timelines. No continuous animation or repaint timer runs in the background.

App rows show desktop icons (with a generic fallback), duration, share of usage, and a signed comparison badge. Search filters by application name while retaining usage order. The entire dashboard uses one vertical scroll area; narrower panels stack statistics and app details. The overview card uses the same tonal styling and reduces app rows at small sizes. Surfaces, accents, focus states, and motion settings follow DMS.

## Archive and data controls

Data is stored in `$XDG_STATE_HOME/dms/plugins/wellbeingInsights/archive.sqlite3`, normally `~/.local/state/dms/plugins/wellbeingInsights/archive.sqlite3`. The archive has no automatic expiry. Source snapshots are imported on activation/reconnect and every 60 seconds; the timer also detects local date rollover. Closing the dashboard does not stop archiving.

Plugin settings show tracking connectivity, last successful sync, and operation results. Enter an **absolute file path** for:

- **Save JSON backup:** exports the full archive, reset bookkeeping, and schema version. An existing file at that path is replaced atomically.
- **Restore JSON backup:** validates the backup, requests confirmation, saves a recovery SQLite copy alongside the archive, then replaces the archive transactionally. Later DMS imports update restored history using current source totals.
- **Export selected period as CSV:** exports daily totals and per-app rows for the last displayed period; defaults to today if the enhanced tab has not been opened. Choose a `.csv` path. `observed=0` means historical zero usage could not be verified.
- **Clear plugin archive:** requests confirmation and deletes plugin records without touching DMS. Earlier dates are excluded from automatic reimport; today's DMS totals are imported again on the next sync. Recovery files and external backups are not deleted.

Clearing DMS history does **not** clear the plugin archive. Disable/remove the plugin to stop future archiving; removal does not delete its archive. No network requests or telemetry are made by the plugin.

## Limits

- Deleted DMS history cannot be recovered without a backup. Catch-up is limited to DMS's retained 92-day source window.
- Imported historical zeros are uncertain because DMS generates empty results for missing dates. Zero usage observed while the plugin is tracking is recorded as known.
- A detected drop in the source daily total starts another source segment and preserves the previous one. A reset that occurs and catches up between snapshots cannot be detected; activity between the last snapshot and a clear is unrecoverable.
- Daily coverage means a date was observed, not proof that tracking ran continuously all day. DMS does not supply historical enable/disable intervals.
- Hourly usage, websites, and individual sessions are unavailable from these daily aggregates.
- This is a replacement dashboard tab/card; it does not modify the original Digital Wellbeing settings view or redirect existing shell shortcuts.
- The live desktop layout and compositor behavior require the manual checks below; static and isolated runtime verification do not replace them.

## Verification

Run from this directory:

```bash
python3 -m unittest discover -s tests -v
QT_QPA_PLATFORM=offscreen qmltestrunner -input tests -o -,txt
python3 tests/check_bridge.py
```

The bridge check uses a temporary offscreen Quickshell configuration, synthetic DMS singletons, and temporary state/config/cache/runtime directories. It never loads the user's DMS shell or reads its usage database. It requires `qs` on PATH. Pure Qt tests need QtTest/qmltestrunner. No browser or screenshots are used.

QML linting needs DMS's generated tooling imports (a directory containing the `qs` module):

```bash
qmllint --ignore-settings -W 0 -I "$DMS_QML_IMPORT_PATH" ./*.qml ./ui/v0_4_0/*.qml
```

During development this was checked against a source-only import tree from DMS v2.1.2 and its pinned shared-widget revision. The archive tests use temporary databases and never change the live archive.

## Manual acceptance checklist

- [ ] Install and enable the plugin; compare today's and recent days' totals with DMS.
- [ ] Hide the original tab/card while preserving DMS tracking and limit notifications.
- [ ] Open `plugin_wellbeingInsights` from the card and a shortcut.
- [ ] Select every period, navigate previous/next, enter dates, restart, and verify selection persistence.
- [ ] Confirm unfinished periods compare with the whole previous period, without partial messages.
- [ ] Check signed time/percentage deltas, zero baselines, missing baselines, and previous-only apps.
- [ ] Close the dashboard, use apps, reopen, and confirm background imports continued.
- [ ] Restart DMS and disable/re-enable the plugin; confirm persistence and catch-up.
- [ ] In an isolated test archive, retain records older than 92 days and simulate DMS counter resets.
- [ ] In an isolated test archive, export CSV, back up, restore, reject a malformed backup, and clear.
- [ ] Check light/dark themes, translations, narrow/wide layouts, small/large cards, chart scrolling, and keyboard navigation.

Implementation details are in [the architecture document](docs/architecture.md).
