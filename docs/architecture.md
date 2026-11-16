# Digital Wellbeing Insights architecture

This document explains permanent archival and comparison decisions for the DMS extension. Runtime dependencies are DMS 2.1.2's QML services/widgets and Python 3's standard-library SQLite support. It records the architectural choices for this feature; no separate development journal is maintained.

## Ownership and data flow

DMS owns focus/idle tracking and limit notifications. A composite plugin supplies `daemon`, `dash`, and `dashCard` surfaces. `InsightsDaemon` registers itself as the plugin's shared `controller` via `PluginService.setGlobalVar`; the surfaces bind to its results and request queries through it.

The daemon lazily creates one normal desktop window, exposed through the `wellbeing-insights` IPC target (`open`, `close`, `toggle`, `status`). The dashboard adapter and window reuse the versioned `InsightsView` component, with separate `selection` and `window` query keys and `selection`/`windowSelection` persisted choices. Both use the same serialized archive queue. Closing the window hides it without stopping the daemon; disabling the plugin destroys it. The installer creates an app-launcher entry unless `--no-launcher` is set.

The daemon requests `wellbeing.summary` with `days: 92` from the existing DMS connection. A single queue serializes ingestion, analytics, and data-control operations through a short-lived Python process. Requests go through stdin as JSON, followed by EOF; stdout contains one JSON response. stderr is reserved for diagnostics. Commands use argument arrays, without a shell.

UI period changes are coalesced by request key. The overview's today result and the selected-period result are independent. The queue has a 30-second helper timeout; DMS requests have a 15-second timeout and connection generation checks to reject stale callbacks. A 60-second background timer handles imports and detects midnight; there is no chart animation timer. Hidden tabs do not request analytics or instantiate app/chart delegates.

Chart inspection evaluates the same bounded cubic path used for drawing. A short QML property animation moves the cursor's x coordinate, and its y position is evaluated on the curve each frame. Gaps and initial entry snap without interpolation, and reduced-motion mode bypasses easing. The chart image repaints only for data/layout/theme changes; scene-graph markers animate separately. Vertical wheel events are explicitly forwarded to the containing DMS list, while horizontal gestures route to scrollable timelines.

## Persistence and reset handling

The archive is independent of plugin installation files, under the XDG state directory. SQLite transactions make batch imports and restore atomic. Directory/file permissions are private. Schema version 1 is created from version 0; unknown schema versions are rejected rather than overwritten. There is no existing plugin schema to migrate yet.

Each day stores archived active/app totals, the latest source counters, accumulated offsets from detected resets, and an observation marker. When the source active counter drops, its last value is added to the offset. The new source value is then added to that offset. Per-app offsets follow the same reset boundary. Repeating a snapshot updates the same row without counting it twice. Missing dates are never removed, and historical DMS clears retain archived contributions.

Imported zero-only historical days are stored as unknown, because DMS's API does not distinguish absent records from zero records. Positive days and a current date observed while tracking are known. Comparisons use recorded totals when each period has at least one observed day. The query returns additive comparison availability/reason and observed/calendar-day counts for tooltips; absent baselines still produce null deltas. An observed day does not prove continuous tracking within that day, a distinction that the upstream aggregates cannot establish.

Explicit archive deletion removes rows and records an import floor at the deletion date. Older DMS days will not automatically return. Today's source counters can return on a subsequent sync; the confirmation explains this. Deletion leaves DMS and previously exported/recovery backups unchanged.

## Analytics and helper contract

`helper/main.py` reads one JSON object and writes `{ "ok": true, "result": ... }`, or `{ "ok": false, "error": ... }` with exit status 1. Supported operations are:

| Operation | Request fields | Result |
|---|---|---|
| `ingest` | `today`, `days` (`date`, `active`, `apps`) | Import count and last-sync timestamp |
| `query` | `kind`, optional `anchor`, `start`, `end`, `today`, `first_day` | Current/prior aggregates, deltas, app rows, chart buckets, sync timestamp |
| `status` | None | Archive location and metadata |
| `backup` | Absolute `path` | Versioned JSON file location and day count |
| `restore` | Absolute `path`, `confirm: true` | Restored day count and recovery copy location |
| `export` | Absolute `path`, `start`, `end` | CSV file location and day count |
| `clear` | `confirm: true`, optional `today` | Confirmation of deletion |

Dates are ISO local calendar dates; usage values are nonnegative integer seconds. Week starts use Sunday=0 through Saturday=6, matching DMS after locale normalization. Unknown operations, malformed source/backup records, future selections, and reversed ranges fail without partially applying a batch.

Current calendar periods include usage accumulated so far. Their baselines cover the entire previous calendar period. Custom baselines immediately precede the selection with identical day counts. All time has no baseline. Percent change is `(current - previous) / previous * 100`; division by zero and unavailable coverage yield null percentages. Daily averages use elapsed days through today or the full completed range. No partial-period UI messaging is generated.

Python reads only the requested ranges and sends aggregate results to QML, rather than retaining the lifetime archive in the shell. Charts use daily buckets except yearly views and custom/all-time ranges above 92 days, which use monthly buckets. Both current and prior app IDs are returned so disappearing apps still show negative deltas.

## Backup, installation, and compatibility

JSON backups include source/reset bookkeeping so later imports remain idempotent after restoration. Validation checks totals against source plus offsets before touching the database. A SQLite recovery backup is made before replacing all rows in one transaction. File exports use temporary sibling files and atomic replacement; app IDs that could become spreadsheet formulas are escaped in CSV.

The installer stages runtime files, renames an existing installation into a hidden backup, and replaces it atomically with rollback on rename failure. It does not enable the plugin or change DMS settings. Visual replacement is performed through DMS's existing tab/card controls. Built-in `wellbeing` shortcut targets remain unchanged.

The plugin relies on DMS service APIs rather than modifying its backend or opening its BoltDB. Runtime compatibility is initially verified against DMS 2.1.2; future upstream API changes may require adaptation. Permanent storage does not restore source data already deleted or data missed outside the 92-day catch-up window.
