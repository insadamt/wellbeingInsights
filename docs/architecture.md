# Digital Activity architecture

This document explains the permanent archive, approved app identities, Network observation, bounded analytics, and DMS presentation lifecycle. Dependencies are DMS 2.1.2 services/widgets, Quickshell/Qt, and Python 3.10+ standard-library SQLite. It records the existing architecture and performance findings; no separate journal is maintained.

## Ownership and scheduling

DMS owns focus/idle tracking and limit notifications. The composite plugin supplies `daemon`, `dash`, and `dashCard` surfaces without changing DMS or reading its BoltDB. `InsightsDaemon` publishes the shared controller through `PluginService.setGlobalVar`. It requests `wellbeing.summary` with `days: 92` at activation/reconnect and after the first minute following local date rollover, so DMS has time to credit yesterday. Between reconciliations, Today is projected in QML from `WellbeingService.today` and the cached archive baseline (reset offsets, app aliases, and yesterday comparison). The dashboard and Today search/page requests use that projection without a Python query. Changed usage is written as one batch after 15 minutes, with observed reset checkpoints; routine writes do not schedule a Today query or completed-period snapshot work. Explicit app detail, backup, and export requests flush pending usage first. Failed reconciliations retry with a delay.

The daemon answers and announces; its parts do the work:

| Part | Responsibility |
|---|---|
| `InsightsDaemon` | Requests and their answers, the published reports, what changed and who hears of it |
| `HelperQueue` | One helper at a time, what goes before a request, time limits; a helper that dies counts as a refused request |
| `ScreenTimeSync` | DMS's history into the archive, resets, midnight, and today live between two saves |
| `Preferences` | The plugin's settings, and what a backup carries of them |
| `WindowHost` | The window's life and its IPC calls |
| `ActivitySource`, `ActivityBatch`, `KeyboardCollector`, `ScreenCollector`, `NetworkCollector`, `AiCollector`, `CatalogCapture` | One recorder each |

One queue serializes short-lived Python helper operations, including archive writes and derived-cache builds. JSON travels through stdin/stdout; stderr carries diagnostics. Commands use argument arrays, without a shell. Visible analytics and Today take priority over metadata/backfill jobs. A helper has a 30-second limit, and ten minutes for whole archives; DMS requests have a 15-second timeout and connection-generation checks. Wellbeing uses this queue without a dedicated process. Keyboard adds a session-scoped local companion and uses the same queue for its SQLite operations.

Equivalent Today queries share one operation and fan out to subscribers using their current tokens. Same-day cached statistics publish synchronously, remaining readable during refresh and failures. Midnight removes old Today snapshots/subscribers before requesting the new day. Changed imports, merge/undo, restore, and deletion invalidate affected in-memory results; repeated identical daily values do not force analytics rebuilding. Tokens reject stale app/period/page responses. Archive actions have unique queue keys and return matching completion/failure tokens, so a background read cannot masquerade as a form result and separate actions are not coalesced. Sync timestamps update only when a response supplies a valid nonempty timestamp; catalog/paging responses cannot clear it. Explicit deletion still clears sync state. Each view retains one detail result, not a dictionary of every visited app.

## Dashboard and window

`InsightsWindow` is created on demand and released on the event turn after it closes. An open during its asynchronous creation is fulfilled when it is ready; close and toggle can cancel it. A minimised window keeps its state and asks for nothing. Opening always starts on today's overview, or on the app or page passed to `openWindow(appId, page)`. The period is never saved.

All presentation ships in one directory, `ui/v2_0_0_dev_38`. DMS reloads plugin entry points under a new URL, but Qt can keep QML and JavaScript cached under old paths, so an update that changes any of it must move the directory and change the entry points and the installer together. A release that leaves it alone, such as one with new API prices only, keeps the directory.

| Part | Files | Responsibility |
|---|---|---|
| Shell | `InsightsView`, `Pages.js`, `Sidebar`, `PeriodBar`, `HeaderButton`, `FocusFollower` | Where you are, the shared period, the header, keyboard shortcuts, one lazily built and kept host per page |
| Page contract | `Page` | A page describes its title, back label, actions, filters and views; the shell draws them, so the frame never moves |
| Data | `ReportQuery`, `OverviewReport`, `AppPageCache`, `CatalogPages` | One guarded question each; paging of long lists |
| Reading | `Headline`, `HistorySection` (`BarChart`, `PeriodTrend`), `PatternSections` (`YearCalendar`, `RhythmGrid`), `DataTable`, `RankList`, `FigureTable` | What every report page is made of |
| Overview | `TrackBoard`, `OverviewTrack` | Five sources on one axis, on the page and in the dashboard |
| Changing | `Sheet`, `Field`, `SelectField`, `DateSpan`, `DatePicker`, `ChoiceRow` | Every form and confirmation |
| Motion | `Settle`, `Fade`, `PageMotion`, `RollingText`, `ShareBar` | Shared durations; zero with reduced motion |
| Words and numbers | `Comparison.js`, `Buckets.js`, `Scale.js`, `Measure.js`, `Sources.js`, `Tone.js`, `Ink.js`, `Mirror.js` | Phrases, axis labels and steps, formats, colours, right-to-left placement |

**Questions and answers.** `ReportQuery` asks again when its request changes, keeps the last answer on screen until the new one arrives, and drops answers to older questions by token. `answered` holds the request the shown report belongs to; headings, legends and comparisons read the period from it and never from the control, so a figure cannot stand under the name of a period that has not arrived. Where today's live screen time replaces a report's total, it brings its own comparison with it, so a part of today is never set against a whole yesterday. The daemon keeps the last answer per slot in `answers`, so a page opened again starts with it and refreshes in place; emptying `results` invalidates them. Sources that change every second are paced per page.

**Changes** are one component, `Change.qml`, on every surface. It reads the chosen style from DMS's own settings store (`SettingsData.getPluginSetting`), which notifies its readers, so no page, tile or card has to hand it down. `Comparison.js` writes both styles, `Comparison.CHANGE_ROOM` is the width that holds the longest of them.

**Charts** are plain rectangles. A bar keeps its identity by position, so a new period reshapes the bars; the previous period is an outline where it was higher and a cut line where it was lower. Null draws nothing and a measured zero keeps a sliver.

**Lists.** Applications and the catalog use indexed helper pages, never an unbounded model. `AppPageCache` keeps three pages of 50 rows with generation guards. Virtualised delegates do not fetch while pooled or hidden. Today's list applies the same search to its live projection without starting the helper.

**Sheets** take the keyboard from the first frame, step back out of nested steps with Escape, and state the missing input beside the disabled action. Changes go through `runAction` and match their reply by token; the helper checks them again against the membership or dates the person saw.

**Layout.** Tables drop columns by priority, and columns of changes without any change; a single change that cannot be told is a dash. The sidebar shows only icons below 58 text widths, and a page's action in the header below 26, so its name stays whole. Rows of a `TrackBoard` that share a unit share one scale (agents); rows of different units each keep their own (overview). Anything placed by coordinates goes through `Mirror.js`; anchors and rows mirror themselves. Physical drawings (keyboard, mouse, screen) never mirror.

**Dashboard.** `DashboardSummary` is a DMS widget grid; DMS owns the layout and options. Tiles that show other sources share one `overview_query`, asked only while one of them is on the grid. New tiles are only offered, so saved layouts stay as they were.

`tests/check_startup_ui.py` drives the shell and everything that changes data; `check_network_ui.py`, `check_peripheral_ui.py` and `check_ai_ui.py` cover their pages. All of them run `tests/fixtures/UiSteps.qml`, which clicks and types through named steps.

## Keyboard collection and lifecycle

Linux systemd socket activation creates one collector per permitted local UID connection. The collector reads eligible keyboard, media-key, and pointing nodes for saved physical devices through a dedicated service account. Device descriptors close when the DMS client suspends, the logind session becomes locked or inactive, the system sleeps, or the lease disconnects. Collection resumes only after reauthorization. udev grants the service account read-only ACLs on the eligible nodes. Socket users receive only status, opaque device IDs, and aggregate batches. The host key authenticates device fingerprints and is stored outside the Git checkout.

The Rust module counts the first key-down until release and records evdev auto-repeat events separately. Both counters are grouped by source and local hour in memory. Python writes immutable sequenced batches through the ordinary DMS helper queue. A single archive receipt tracks the active writer and is updated atomically with counts. Backup waits for the collector barrier and the next regular delivery if a partial batch is pending. Archive actions cannot force shorter export intervals. Clear and restore retire the connection before replacing archive state, invalidating the previous receipt. Forced termination can lose an unsaved partial batch.

The keyboard archive stores sources, groups, coverage, and an active receipt. Schema 5 adds independent coverage and counts for auto-repeat events. Keyboard backups include authoritative keyboard records. The physical source ID and counts survive rename, merge, and unmerge. A group reads its current member set. UTC offset distinguishes repeated local hours in storage; a day report combines intervals with the same displayed local hour.

## Device identity and ownership

Protocol 4 groups input endpoints by seat and physical parent before classifying them. Equal external fingerprints share one opaque HMAC identity. USB fingerprints use the input bus and the USB hardware parent's vendor and product IDs. Receiver-backed input follows the USB path. Bluetooth fingerprints use valid vendor/product IDs or a normalized Bluetooth address. The built-in discovery fingerprints and reader IDs carry forward unchanged. The collector supplies one suggested type and advertises the device's eligible keyboard and pointing readers independently. Saving a physical device approves all those readers under the existing session and tracking controls. Evdev button events are excluded from keyboard counts. A touchpad's compatibility mouse endpoint is skipped to avoid duplicate pointer counts. The selected type determines report placement. Older protocol-4 companions supply whichever readers they advertise. Devices that expose pointer input alongside a typing interface require the updated companion for both to work.

Schema 9 follows Wellbeing's separation of raw sources and saved identities. `device_hardware` maps a hardware fingerprint to the current and original saved UUID. `device_history` links immutable source keys to hardware and `device_evidence` records conflicts while resolving older source keys. New external keyboard batches use the hardware identity as their source. Reports resolve saved UUIDs through current membership. Merge and separation run in one transaction with a reviewed membership check. Changing type preserves saved UUIDs, hardware ownership and counters. Previous keyboard counters become visible again if the device returns to Keyboard. The original saved UUID returns when its member separates. Identical-model units share a single hardware history by design.

The migration preserves earlier UUIDs, metadata, and counters. An older saved source starts under an Unknown identity for its existing device. Collector evidence can attach it to a single compatible hardware model when all matching legacy sources agree on ownership. Competing fingerprints, owners, and unmatched sources stay under the earlier saved device. The same rules apply to restored archives. Schema 9 keeps a private pre-upgrade SQLite copy and version-9 JSON preserves mappings. Restore clears live observation state until the next collector snapshot.

Fingerprints are keyed by a secret of each computer, so every keyboard and mouse is new hardware after a move. `device_add` therefore accepts a saved device to continue: it creates the hardware's own entry as an original identity, makes the saved device its current one, and so can be separated like any merged member. A mouse takes over the DPI set for hardware of the same name in that device, as long as there is only one value.

Manage devices owns Add, Edit, Merge, Separate and Delete. Confirmed deletion removes the device’s activity after the collector flushes and retires its session. The keyboard filter and its totals use registered device ownership. It reuses the window's Back action and DMS components. Keyboard activity reads hourly counters and pointing activity reads observed presence and last-seen timestamps. Device actions and observations use the existing serialized archive queue. Add verifies the current collector lease, while renaming and membership changes apply independently of the collector. A suspended or unavailable lease hides pending detections and prevents stale confirmation.

## Network collection and coverage

The daemon owns a single unprivileged Python companion. It subscribes to rtnetlink link multicast and nl80211 configuration and MLME multicast. It reads a baseline and reconciles notifications with the current link list and associated station state. It reads link-byte counters through `RTM_GETLINK` and `IFLA_STATS64` every five seconds and on relevant events. Wi-Fi uses the kernel's station interface state and already-associated BSS records. It never initiates a scan. Separate event and request sockets keep dump replies independent of lifecycle events. [Linux interface statistics](https://docs.kernel.org/networking/statistics.html), [Linux nl80211 specification](https://docs.kernel.org/netlink/specs/nl80211.html)

The physical scope uses device-backed links and excludes stacked and virtual link kinds. A hardware Wi-Fi radio contributes at most one station interface to the physical total. Individual interface totals use consecutive counters for the same link incarnation. The archive takes global peaks from the sum of simultaneous physical deltas, and divides global bytes by observed sample time for average speed. Per-hour traffic uses the observation's ending hour. Intervals crossing local midnight retain measured connected duration, with bytes omitted because they cannot be split. Missing increments stay absent; a measured zero remains zero.

SSID identity uses the exact kernel-reported bytes. The display label escapes nonprinting and malformed bytes. Group membership points to stable SSIDs and is applied when reading historical data. A session's period totals use attributed bytes and observed duration for the selected calendar dates. Timestamps show the first and last confirmed observations. A same-SSID roam retains the session while the association is known. An unobserved gap, suspend, clock jump, link replacement, or restart starts a new baseline. Kernel counter decreases discard that interval's byte delta. If the connection across the interval is uncertain, valid bytes can still count for the interface and physical total. Recovery seals open sessions at the last recorded observation, and an already-active association starts an observed fragment.

The archive keeps those fragments; `network_reports.history` joins them for reading. On one interface, consecutive fragments of the same network belong to one session when the break between them is at most two minutes (`SAME_SESSION_MS`) and no other network lies in between. On a real archive this turned about 430 stored fragments of one month into 94 sessions, in 15 ms; 252 of them had begun within five seconds of the previous one. A session takes the start of its first fragment, the state of its newest one, and the sum of their observed durations and bytes within the period.

An archive lock gives one companion ownership of sampling. Each sample commits counters, sessions, and the current writer lease in one SQLite transaction. The existing JSON helper queue runs reports and group actions, and Network reports and backups read coherent SQLite snapshots. Clear and restore discard the runtime lease, so the companion seeds a fresh baseline on the next commit. Version-11 backups preserve history and group membership, seal open sessions at their last observation, and omit live state. Chart queries use indexed hour totals and coarsen older ranges. History pages return 30 finished sessions, with running ones ahead of the first page, and totals scoped to the selected period and entity. The QML workspace refreshes only when visible.

## AI Activity import and statistics

The counting rules, their validation against real local history and the known gaps of each agent's logs are in [the AI Activity validation](ai-activity-validation.md). `tests/ai_reference/` is an independent counter written from those rules; `tests/ai_parity.py` compares the importer with it per day, period and model.

**Import.** `helper/ai_import.py` is a separate companion started by `AiCollector.qml` at `nice 10`: five seconds after the plugin starts, every five minutes, when an AI page opens (at most once per 30 seconds) and after a clear or restore. A `flock` on `ai-import.lock` keeps one importer per archive. It reads Codex rollouts (plain and `.zst`, sessions and archived sessions, `~/.codex` and `~/.codex-*`), the Codex catalog SQLite read-only (`mode=ro`, `query_only`) to exclude sessions under a remote host, and Claude Code transcripts including subagents. It never opens credential files, request payloads, file history or prompt history. Files are parsed outside transactions; writes are batched (64 files or 1.5 seconds) in `BEGIN IMMEDIATE` transactions so helper queries and Network samples are not blocked for long. A file whose size, modification time and inode are unchanged is skipped, and `RULES_VERSION` forces a re-parse when the counting rules change.

**Storage.** Schema 12 adds these tables:

| Table | Contents | Backed up |
|---|---|---|
| `ai_files` | Per log: digest of the path, identity, state (imported, excluded, skipped, unsupported) and diagnostic counts | No (rebuilt) |
| `ai_events` | Every candidate event of every file with its key, rank and turn scope | No (rebuilt) |
| `ai_turns` | Which session contains each Codex turn | No (rebuilt) |
| `ai_records` | One counted prompt or response per key: day, hour, agent, session digest and kind, model, token categories, derived flag, client and effort | Yes |
| `ai_lineage` | Claude Code fork lineage digests | Yes |
| `ai_accounts`, `ai_periods`, `ai_bills` | Manual accounts, activity periods and bills; schema 13 adds each bill's plan preset, VAT mode, rate and amount | Yes |

Session, request, item and file identifiers are stored as truncated SHA-256 digests. No text from a log is stored except model names and client and effort labels.

**Ownership.** Each file's events replace that file's earlier events, then only the touched keys are resolved. The winner of a key is the eligible copy with the lowest rank. A Codex copy is eligible only from the earliest session containing its turn, so forks never count an inherited turn twice, even when that earliest session is itself excluded. Claude Code ranks by timestamp, then fork depth from `ai_lineage`, so a fork's copied rows lose to their origin. Records restored from a backup without a log compete with logs on the same terms, and a record is deleted only when its own log is still known and no longer contains it. A log that disappears keeps its records. A clear or restore increments `ai_generation`, and a running import aborts at its next batch instead of writing into the new archive. `ai_floor_ms`, set by clear, drops events older than the clear.

**Statistics.** `helper/ai_reports.py` (`ai_query`) computes every figure for the exact period and filter inside one read transaction. It first groups the needed days of `ai_records` into a temporary table, one row per hour, session and model, split by which token counts are missing and by prompt-size band (`roll_up`), and runs its dozen queries on that. On a real archive this turns about 92,000 records into 5,000 rows: a year answers in 186 ms instead of 674 and the account listing in 140 instead of 494. The step itself changed no figure in 64 compared reports. Distinct sessions are counted per filtered set, never summed from days. Calculated (derived) values are returned separately, unreported token categories are null, and chart buckets before the first imported day or in the future are null. A previous period that ends before the first imported day has no comparison. Agents start on different days, so `recorded_since` returns two dates for a period: the first day anything was recorded, and the first day every agent used in the period was. A previous window that starts before the second is `uneven` and gets no percentage; each agent and model keeps its own comparison when its agent's logs reach back far enough. With one agent chosen, days before its first log are gaps. Charts use hours for a day, days up to 120 days, months for a year or longer, and years past six years. Attribution joins records to `ai_periods` by local day; periods of one agent never overlap, and days without a period are Unassigned. `helper/ai_accounts.py` validates and saves accounts, periods and bills in `BEGIN IMMEDIATE` transactions and returns the full listing, including up to 50 recent unassigned stretches and the plan presets from `helper/ai_plans.py`.

**Estimated API cost.** `helper/ai_pricing.py` is a dated local catalog (snapshot 2026-12-22, catalog version 2) of standard first-party API rates per token type, keyed by exact model ID and documented aliases, with prompt-size tiers. `ai_reports.cost` groups the filtered responses by agent, model, derived flag, prompt-size band and missing buckets in SQL, so the same period, agent, model and account filters apply; `estimate` returns the low and high end per token type and multiplies integer token sums by micro-dollar rates and rounds once. The overview and model views return `current.cost`; the model view also returns its rate card. Nothing is fetched at runtime. Pricing sources, assumptions and coverage rules are in [the AI Activity validation](ai-activity-validation.md#estimated-api-cost-and-bill-presets).

**Bills.** `amount_cents` is always the amount charged. Saving a bill with VAT stores `tax_mode` (`added` to a pre-VAT price, or `included` in an entered total), `tax_rate_bp` (2000) and `tax_cents`, computed once with half-up rounding to cents; the form reopens the amount as entered, so saving unchanged stores the same values. A CHECK keeps the four columns consistent. Presets fill the form only and are stored as an identifier; prices are never re-read for saved bills. A bill that ended before the first log of its account's agents has no usage (`null`, not zero) and is left out when an account's use is weighed against its bills.

**Backup.** Version-12 JSON adds an `ai` section with records as column lists, lineage, accounts, periods, bills and the clear floor. Version 13 adds `preset`, `tax_mode`, `tax_rate_bp` and `tax_cents` to each bill; version-12 bills are decoded with these empty, and a bill whose VAT does not match its amount is rejected. Restore validates every row (types, ranges, digests, enumerations, non-overlapping periods and bills, references) before replacing anything. Restoring version 11 or earlier keeps all live AI tables, including parse state. A version-12 or 13 restore empties the rebuildable tables, so the next import re-reads logs that still exist and resolves them against the restored records without double counting.

**Interface.** `AiPage.qml` owns the agent and account filters for its four views; the period is the shell's. Edits go through `AiAccountSheet.qml` and `runAction`, and return the new listing, which replaces the shown one at once.

## Wellbeing archive records

State is independent of installation files under `$XDG_STATE_HOME/dms/plugins/wellbeingInsights/`. Directory/database permissions are private. Migration from schemas 1–13 makes a private recovery copy and updates to schema 14 in one transaction. Schema 14 only replaces the day index of `ai_records` with one that covers every report column. Schema 12 to 13 only adds four nullable `ai_bills` columns (`ALTER TABLE … ADD COLUMN`), so existing bills keep their values and record no VAT. A failure leaves the original schema usable. Unknown future versions are rejected. Tests inject migration failure and verify original counters/schema survive.

| Tables | Responsibility |
|---|---|
| `days`, `metadata` | Original daily JSON counters, observed coverage, reset/source offsets, import floor, sync metadata, and the running totals of the last eight days (`running:<date>`) |
| `daily_apps` | Indexed `(date, raw_id)` projection of authoritative screen-time totals |
| `computer_days` | Daily totals of other computers this archive has been on, a part of the `offset_*` columns; made by the first move |
| `activity_days`, `daily_activity` | Observed event dates and indexed raw opening/switch counts |
| `activity_receipts` | Last acknowledged write sequence per daemon session for idempotent retries |
| `identities`, `sources` | Stable identities, approved mappings, original identities, preserved names/icons and installation evidence |
| `merges`, `dismissed` | Reversible mapping/presentation history and dismissed suggestion pairs |
| `snapshots`, `app_snapshots`, `snapshot_cursor` | Rebuildable completed-period overall/per-app aggregates and bounded registration progress |

DMS reports the running minute before it saves it and drops a gap of more than two minutes, so after a crash, a kill or a suspend its counter can come back up to 120 seconds short. A reading that much lower, in total and for every app, is the same count: the higher one stands until the count has caught up (`store.continues`, and its twin in `ScreenTime.js` for the live report). A larger decrease is a reset: the last saved counter is added to the offset and a new segment starts. App offsets follow the same reset boundary. Reimports replace the source contribution rather than adding it. Identical daily values avoid rewriting indexed rows and invalidating snapshots; bookkeeping changes are still saved when necessary. Missing dates never erase old usage. Unobserved activity lost between snapshots/reset boundaries cannot be reconstructed.

Versions before this rule took a short counter for a reset and added the day so far a second time. A full import takes that back (`computers.drop_recounts`) where it can be proven: a reset makes DMS forget every day, so while it still reports an earlier day exactly as the archive saved it, there was none, and an offset that fits into the later day's counter is a part of it.

**Moving between computers.** Only screen time is read again from a source that keeps its own history, so only it can be lost or counted twice when an archive moves. A restore sets the `restored_days` mark. DMS's next full report settles whose totals the archive holds (`helper/computers.py`): DMS never changes a finished day, so if most finished days are equal, or no shared total has shrunk, the archive continues this computer. Otherwise its totals move from `source_*` to `offset_*` and are kept in `computer_days`; if this computer's own earlier totals are among those, they are taken up again. A day is therefore the sum of each computer's last known total, in any order of moves. Nothing about a computer is stored, only a random label per set. The table raises no schema version, so an older plugin can still open the archive; it then behaves as before. `tests/test_moving.py` checks random moves between three computers against a plain model.

Positive historical days and the current date observed while tracking count as known. Synthetic historical zeros remain unknown. An absent app on an observed date is a known zero; unknown dates and future dates remain gaps. An observed date does not imply uninterrupted tracking within that day.

## Event tracking in v1.1.0

Quickshell's foreign-toplevel model reports window insertion and removal. A toplevel can contribute one opening after its initial app ID arrives. Focus uses the native active toplevel and DMS's compositor fallback. Focus changes credit the destination app ID. Empty focus, DMS surfaces, same-app window changes, and later app ID updates on the same toplevel do not add switches. Starting, reconnecting, and unlocking seed a baseline after the compositor's initial notifications settle.

Tracking follows DMS’s screen-time enablement and the DMS lock state. The daemon records event coverage after it observes the compositor window API and tracking is active. It batches event increments by local date and raw app ID on a short deadline, then sends them through the existing serialized SQLite worker. The receipt and daily increments commit together. Each session's write sequence makes replay after a lost reply idempotent. Backup and destructive archive operations flush older event increments first. Forcibly stopping the shell can lose a pending batch.

Event reports query indexed day totals and app counters and use the current source-to-identity map, so merges and reversals apply immediately without losing source attribution. Screen time retains its existing live cache and completed-period snapshots. Event charts use independent coverage, and event averages divide by observed days. UI results include the selected metric so page caches cannot mix units. The metric setting is saved through DMS plugin settings under the unchanged plugin ID.

### v1.1.0 release validation

67 Python tests and 43 Qt 6 test results passed. The offscreen DMS 2.1.2 integration verified the metric picker, persisted selection, overview/dashboard and app-details routing, and existing archive and navigation behavior. The 100-window, ten-import resource check had a 60 ms median warm frame. SQLite migration, backup/restore, retry deduplication, and identity rollups used isolated archives. An isolated local Git remote verified DMS CLI update and removal. Direct GitHub installation and live compositor acceptance remain on the manual checklist in the README.

## App catalog and explicit combination

Each raw app ID initially receives a deterministic UUID-based identity. Reusing that ID continues its history. Different IDs are never mapped together automatically. DMS may already collapse applications sharing a raw ID; this plugin cannot separate that history afterward.

`CatalogCapture` pages source IDs at activation, when new sources arrive, and on relevant desktop/icon index changes. It resolves local desktop entries/icons and passes metadata to the helper. Desktop/AppStream evidence may identify installation source, component/desktop IDs, and edition. Missing/generic values preserve prior valid data. No complete metadata scan occurs on each usage import.

Local icon bytes are copied into `icons/` under content-hash filenames, deduplicated, and loaded on demand at bounded image size. Supported formats are PNG/SVG/WebP/JPEG/ICO/XPM up to 1 MiB. Active/external SVG resources, unsupported assets, and unresolved provider URLs are rejected/fall back. Archived files are independent of the app installation; backup assets are validated against filenames/hashes.

Suggestion matching uses available component/desktop IDs or non-generic display names, constrained by edition. Stable/Beta/development matches remain separate. Pairs that share an app are joined into one suggestion, so three entries of one app are one decision; each carries its entries with their time and last use, the most used first. Dismissing one keeps all its entries apart. Manual catalog selection remains available when metadata cannot establish a match.

Merge preview uses a savepoint and transient mappings to compute selected-period and All Time statistics, then rolls back. Confirmation includes the selected membership signature so a changed group cannot silently approve a stale preview. The user chooses the display name and an existing selected icon. A confirmed transaction changes mappings/presentation and records their prior state; raw daily/reset records remain intact. New IDs still require approval.

The Apps destination pages current merged groups and allows their name and archived icon to be changed or a single source app to be separated. Uploaded icons use the same validation and content-addressed storage as captured icons. A partial separation invalidates overlapping whole-merge undo history so it cannot restore obsolete mappings. The reviewed membership signature rejects stale edits and separations. Usage recorded before and after a merge follows its original source IDs. Peaks/active days are recomputed from combined per-day counters rather than sums of individual peaks/day counts. Screen-time totals never change when app identities are combined.

## Snapshots and comparisons

Completed calendar weeks/months/years have overall and per-app snapshots containing totals, observed coverage, peaks, active days, and trend buckets. Weekly keys include DMS's first weekday; monthly/yearly keys are independent of it. App snapshots stream one identity at a time from grouped indexed records. A clean completed-period read does not rescan daily records.

Backfill registers at most 32 source dates and builds one dirty period per operation. The persistent registration cursor avoids repeatedly scanning the whole history. Date rollover registers newly completed periods. Requested dirty snapshots rebuild before returning, including comparison snapshots. Changed historical imports/reset values mark only containing periods dirty. Merge/undo marks periods containing affected source IDs. Restore/deletion rebuild/discard all derived state as appropriate.

Current weeks/months read bounded daily ranges. Current years and All Time compose disjoint completed year/month aggregates plus unfinished portions. Custom selections use indexed range queries. Source records remain authoritative; snapshots can always be discarded/rebuilt and are excluded from backups.

Every report returns a `comparison_basis` from `pacing.py`, and the interface words it (`Comparison.phrase`):

| Mode | Meaning | Percentage |
|---|---|---|
| `full` | A finished period and the whole one before; a custom range and the equally long one before it | Yes |
| `elapsed` | A running period and the same stretch of the one before, cut at the current hour where hours are known | Yes |
| `whole` | A running period and all of the one before, when the request says `compare: "whole"` (**Compare with** in the settings) | Yes |
| `full_partial` | Today and all of yesterday, because the source only knows whole days | No |
| `uneven` | The earlier window starts before everything was recorded; `since` names the first complete day | No |
| `none` | All Time | No |

An earlier period without any record keeps its mode and has no previous value, which reads as "Not recorded".

**Screen time by this time yesterday.** DMS keeps one total per day, and no hourly measure of the plugin matches it: hours of screen focus differ from it by up to half. `running_total.py` therefore notes the total at every save of the current day and answers what it was at a given minute. Use cannot run faster than the clock, which bounds the value between two notes from both sides; the middle is used when the bounds lie within 20 minutes, and otherwise there is no answer and the day stays `full_partial`. `ScreenTime.js` holds the same rule for the live total. How apps shared the total at that minute is unknown, so their changes are hidden while today is running.

The daemon adds `compare` to every report it asks for (`frame`), and changing the choice raises `archiveRevision`, so an answer already on its way is dropped. Against a whole period, `marked()` in `pacing.py` (twin `counted()` in `ScreenTime.js`) adds `open` to the change of a total that is still below it, and `Change.qml` draws that neutral. Averages do not add up over a period and are never marked.

Both periods need at least one observed date, not complete coverage. Totals use recorded values; averages divide by elapsed calendar days for ongoing periods and all calendar days for completed periods. App shares divide by recorded screen time. Zero baselines return a signed time delta and null percentage; absent records return unavailable comparisons with reason/coverage metadata. Previous-only apps remain visible with negative deltas. No partial-period banners are generated.

## Helper interface and recovery

`helper/main.py` accepts one object, returning `{ "ok": true, "result": ... }`, or `{ "ok": false, "error": ... }` with status 1. Dates are ISO local dates and usage is nonnegative integer seconds. Weekday numbering is Sunday=0 through Saturday=6.

| Operation | Purpose |
|---|---|
| `ingest` | Validate/import daily screen-time counters and return changed dates, new sources and sync metadata |
| `record_activity` | Commit a sequenced event batch of observed dates and raw app counts |
| `query`, `app_query` | Existing period statistics/deltas/chart/comparison fields, with canonical identity/name/icon/source information |
| `app_list`, `catalog_list`, `catalog_sources` | Bounded pages (maximum 50), searches, tokens; no unbounded QML app cache |
| `catalog_update`, `suggestions`, `dismiss_suggestion` | Preserve metadata and review suggestion-only matches |
| `merge_preview`, `merge`, `merged_groups`, `undo_merge`, `update_group`, `remove_group_member` | Preview, explicit approval, paged groups and selective reversal |
| `snapshot_work` | Bounded historical registration/build and continuation indication |
| `device_observe`, `device_catalog`, `device_add`, `device_assign`, `device_update`, `device_merge`, `device_separate` | Approved device setup, observation and source mappings |
| `pointing_record`, `pointing_catalog`, `pointing_rename`, `pointing_merge`, `pointing_unmerge` | Pointing device inventory and reversible membership |
| `network_query`, `network_group_save`, `network_group_remove` | Scoped traffic and sessions, Network rankings, and reversible Wi-Fi group membership |
| `ai_query`, `ai_accounts`, `ai_account_save`, `ai_account_delete`, `ai_period_save`, `ai_period_delete`, `ai_bill_save`, `ai_bill_delete` | AI Activity statistics by period, agent, model and account; manual accounts, activity periods and bills |
| `overview_query` | Totals, comparisons and aligned buckets of the five sources, with the top apps and models |
| `status`, `backup`, `backup_check`, `restore`, `copies_delete`, `export`, `clear` | Archive path, size, first day, last backup and safety copies; what a file holds beside the archive; explicit data controls |

Version-13 JSON backups contain Wellbeing history, app catalog and icon assets, device and screen statistics, Network history and groups, and AI Activity records, accounts, periods and bills. Later additions are optional top-level parts that older plugins skip, so the version stays 13: `saved`, `settings` (`Preferences.qml` reads and applies them), `running` (the course of the last days) and `computers`. Versions 1–12 remain accepted.

`transfer.candidate_archive` builds a complete SQLite archive from a file and checks every part and asset on the way; any defect rejects the file as a whole, with the technical reason in the log. `backup_check` reports that archive's totals through the overview's own report, so the sheet shows the figures the app will show, and what passes the check can be restored. `restore` builds it again, saves a complete recovery backup, writes content-addressed assets, then replaces the SQLite content transactionally. An icon whose file is missing is dropped instead of blocking its app's history. Derived snapshots are rebuilt. Export writes atomically; CSV keeps original columns and appends canonical ID/name, retaining raw source IDs and escaping spreadsheet formulas.

Explicit full deletion clears all owned usage, catalog, mappings/history, AI Activity, snapshots and managed icons, preserving external/recovery backups, DMS data and agent logs. The import floor prevents older DMS dates from returning; today's counters may return on subsequent sync. `ai_floor_ms` likewise keeps AI activity from before the clear from returning.

The installer stages a GitHub checkout, preserves existing Git installations, and retains file-copy installations in a rollback directory when migrating them. DMS owns plugin updates/removal. The optional desktop entry uses TryExec to track availability of the plugin executable. Its launcher uses a dedicated `launch-wellbeing` wrapper. This avoids our desktop entry directly registering `Exec=dms`, which can confuse DMS 2.1.2 process-label matching. The upstream draft references [PR #4263](https://github.com/duxlabs-dev/dux-shell/pull/4263); this change does not patch/upgrade DMS or establish that all upstream process attribution is fixed.

## Measured performance and limits

Before the change, six-second live samples of PID 3627 showed about 69.8% of one CPU core with the plugin enabled/views closed and 75.3% disabled. RSS remained roughly 1 GiB in both. Sustained whole-shell activity therefore persisted without this plugin; snapshots cannot be credited with fixing that upstream/shared-process issue. No Python child was captured in those brief samples (helpers are short-lived).

Isolated benchmarks use a two-day, 30-app archive, the real daemon/helper, source-only DMS contracts, offscreen software rendering, and a settled Today snapshot. They exclude launcher/IPC/compositor overhead and are sensitive to host load. The compact dashboard first frame changed from 55 to 50 ms; ten-open warm median from 44 to 13 ms. Full-window creation is intentionally no longer preloaded: it trades a small opening cost for releasing UI memory. The repeated-cycle results below record this tradeoff rather than promising zero latency.

The resource fixture runs 100 window opens/closes and ten imports. It records RSS/PSS every 20 cycles and helper-operation counts. Final sample numbers are updated alongside the release verification; these are isolated-process measurements, not total DMS memory guarantees.

| Isolated measurement | v0.6.0 | v0.7.0 |
|---|---:|---:|
| Full-window first ready / frame | 34 / 41 ms | 131 / 138 ms |
| Full-window warm median ready / frame | 15.5 / 17 ms | 55 / 58 ms |
| RSS at cycles 20 → 100 | 122,300 → 124,824 KiB | 121,516 → 120,524 KiB |
| PSS at cycles 20 → 100 | 85,794 → 88,319 KiB | 85,142 → 84,151 KiB |

The final v0.7.0 sample plateaued after warm-up rather than growing monotonically. Ten imports triggered eleven Today reads (initial + one per import); opening 100 windows did not itself trigger 100 helper reads. Backfill ran ten bounded operations. This small fixture does not establish long-term live-shell behavior; large archives, themes, real desktop metadata, and compositor work need ongoing manual checks. Completed-snapshot reuse is independently verified with SQL tracing to avoid attributing unrelated rendering/whole-shell activity to SQLite.

Post-install six-second shared-process samples were 63.4% CPU with views closed, 82.7% with dashboard open, 80.2% with the full window, and 79.7% with this plugin disabled (percent of one core). RSS endpoints were respectively 991,416→991,332, 1,017,440→1,020,924, 1,018,604→1,011,552, and 1,014,204→1,003,560 KiB. PSS endpoints were 886,906→888,051, 903,326→906,816, 909,776→902,661, and 901,765→891,122 KiB. One short-lived Python child was sampled with the window open. These short/noisy samples support continued whole-shell investigation, not a claim of a fixed host leak or a reliable plugin CPU reduction.

Live verification upgraded 93 archived dates, preserved every completed daily/reset record, passed SQLite integrity/foreign-key checks, captured 19 names/18 icon files, and completed 13 weekly/three monthly snapshots (no completed year was present). Only this plugin was reloaded and tracking remained enabled. The existing process-label community issue remains an unpublished reviewable draft.


## Version 0.8 presentation validation

The window refactor adds no storage or backup schema changes. Regression checks cover 50 Python tests and 36 QML results, scoped archive-action success/failure, distinct action queue keys, Apps-local wide/narrow inspection, preserved catalog state across destination switches, merge/undo, independent CSV selection, lazy picker routing, relative-path rejection, local backup completion feedback, and existing Today/cache/chart lifecycle behavior. The isolated UI harness uses a DMS picker/confirmation contract stub; host dialog styling/focus and manual theme inspection remain acceptance checks.

The final v0.8.1 100-open/close, ten-import offscreen run recorded a 189/195 ms first ready/frame and 62/67 ms warm medians. RSS samples at cycles 20/40/60/80/100 were 115,468 / 115,028 / 115,488 / 115,844 / 116,160 KiB; PSS was 80,520 / 80,082 / 80,542 / 80,897 / 81,228 KiB. Eleven Today reads served the initial query and ten imports; opening did not add 100 queries. These short samples alone do not establish a long-term plateau or fix the shared DMS process issue. The full window still releases its UI on close; hidden destinations retain only visited page state until that release.

## Interface rebuild, December 2026

Checked on the tree described above: 226 Python tests, 74 QML results, and five offscreen walks (startup and pages, changes to data, network, devices, AI). The walks found and fixed three defects that reading the code had not shown: a freshly opened window ignored the period keys, a sheet received keys only after its entry animation, and a device list lagged behind its own change. Looking at the pages with a simulated note for yesterday found another: the overview set today's live total against a whole yesterday as a percentage. The startup walk now covers that path from the saved notes to the screen.

| Isolated, 100 openings and ten imports, median of five runs each | Before | After |
|---|---:|---:|
| First opening, first complete frame | 281 ms | 282 ms |
| Repeated opening, first complete frame | 66.5 ms, one source | 64 ms, five sources |
| PSS after 100 openings | 116.7 MiB | 125.7 MiB |
| PSS change from opening 20 to 100, range of the runs | −6.9 to +4.3 MiB | −8.8 to +5.1 MiB |
| CPU for the whole run | 7.3 s | 8.6 s |

Both versions ran in turn on the same machine. The rebuilt window costs about 9 MiB and 12 ms of CPU per opening more, because it opens on five sources instead of one; neither version grows steadily.

`patterns.py` derives the previous period per bucket, the hours of the week and the days of a year for every report, and `overview_reports.py` reuses each page's own report, so the overview can never show a different figure than the page it links to.

## Helper start

A helper process starts for every request, so `main.py` maps each operation to one module and imports it on demand. `schema.py` only checks the archive version; `migrations.py` holds the upgrade and is loaded for a new or older archive. `tests/test_helper_startup.py` guards both.

`ReportQuery.keeps` lets a page reuse its last report while the daemon's `evidence` counter, raised by every recording signal, has not moved.
