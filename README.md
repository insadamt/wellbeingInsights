# Digital Activity

A DMS plugin for screen time, app activity, devices, network traffic, and local AI agent usage, with local history and period comparisons. It depends on **DMS 2.1.2+**, its Digital Wellbeing tracking service, and **Python 3.10+ with standard-library SQLite**. DMS hosts the dashboard and desktop window and must remain running. The plugin makes no network requests or telemetry submissions.

Previous screen-time releases were smoke-tested on **Hyprland and Sway** with DMS 2.1.2 on Arch Linux. Openings and switches require a compositor that exposes windows through Quickshell. See the manual checklist for v1.1.0 compositor acceptance.

## Install and enable

Install directly from GitHub. DMS 2.1.2+, Git, and Python 3.10+ with SQLite are required.

```bash
git clone https://github.com/insadamt/wellbeingInsights.git
cd wellbeingInsights
python3 install.py
```

The installer creates a Git checkout in `$XDG_CONFIG_HOME/dms/plugins/wellbeingInsights`, normally `~/.config/dms/plugins/wellbeingInsights`. It preserves existing Git installs and moves a previous file-copy install into a sibling rollback directory. The optional **Digital Activity** desktop launcher keeps its original desktop-entry ID and becomes unavailable when the installed launcher executable is removed. Use `--no-launcher` to skip it or `--remove-launcher` to remove only the desktop entry. `--destination /absolute/plugin/path` changes the install destination.

Use DMS to enable, disable, update, or remove the plugin. The plugin ID, archive location, and `wellbeing-insights` IPC target are stable. The window also opens through the dashboard tab, overview card, or `dms ipc call wellbeing-insights open`.

1. Enable **Track screen time** in DMS Settings → Digital Wellbeing.
2. Enable **Digital Activity** in Settings → Plugins.
3. In Dashboard → Tabs, hide the original `wellbeing` tab and keep `plugin_wellbeingInsights` enabled.
4. Replace the original overview screen-time card with the plugin's Digital Activity card.

Tracking, app limits, and notifications remain owned by DMS. Existing built-in shortcuts retain their original targets. The enhanced dashboard can be opened explicitly:

```bash
dms ipc call dash open plugin_wellbeingInsights
```

## Compact dashboard and full window

The **dashboard tab** includes App openings, Top apps, Weekly activity (the last seven days), Screen time, App switches, and Activity comparison. Enter dashboard edit mode to add, remove, rearrange, or resize widgets; the last three are available from Add widget. App openings, Screen time, and App switches show their own metrics independently. In Top apps options, choose screen time, openings, or switches, and sort by most activity, least activity, or name. Use **Open insights** to open the full window, or select an app to open its Today statistics. The overview card always shows today's screen time.

In **Insights** or **Apps**, use **Search apps** or Ctrl+F. You can type part of a name or source ID, use several words in any order, and omit accents. Insights searches the selected period. Apps searches the full archive, including original names and IDs of combined apps.

Choose **Screen time**, **App openings**, or **App switches** in the dropdown beside Insights search. The choice persists across DMS restarts and applies to statistics, charts, app rankings and details, and dashboard widgets that follow the Insights metric. Top apps has its own metric setting.

The **overview card** is smaller, adapts its number of app rows to available height, and opens the full window.

The **desktop window** has **Wellbeing**, **Devices**, and **Network**, with a separate **Settings** gear. The contextual rail shows the pages for each category. Each destination keeps its state during the visit, and the window title is shown once. Period/calendar controls appear only in their relevant context. General opening starts on **Today**, resetting calendar drafts, search, scroll position, and detail selection. An app-specific opening also selects Today and that app. Minimize/restore retains the current view.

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

## Counting openings and switches

- **App openings** counts each new identifiable application window, including a second window of an already open app.
- **App switches** credits the destination when focus moves between distinct compositor app IDs. Switching windows of one app, focusing a DMS surface, and lock or unlock transitions do not add events. Existing windows and focus establish a baseline when tracking starts or reconnects.
- A recorded day can have **0** events. Dates with no observation appear as **—** or gaps, including screen-time dates from before event tracking started. Event averages use observed days and comparisons require observation on both sides.

## Permanent app identity and combinations

Each distinct DMS app ID gets a stable internal identity. Reusing the same ID after reinstalling continues its history. Different IDs always begin separately, including native, Flatpak, and AppImage variants.

The app catalog preserves last valid display names, original source IDs, available installation metadata, and actual copied icon files. Removing an app or its desktop entry does not erase captured metadata. Missing/generic metadata does not overwrite a saved name/icon. Capture runs on activation, new source IDs, and relevant desktop/icon changes, rather than rescanning every import.

Open **Apps** and select a catalog row to view its statistics. **Back to apps** or Escape returns to the same search and scroll position. **All apps** includes archived and uninstalled entries. Use **Select apps to combine** to show checkboxes. From app details, **Combine with another app** starts selection with that app checked.

**Suggested combinations never merge automatically.** Suggestions explain shared AppStream/desktop IDs or matching installed names; Stable/Beta/development editions remain separate. Dismiss unwanted suggestions or select apps manually. Similar names are evidence to review, not proof of identity.

1. Select two or more apps and choose **Review selection**, or choose **Review** on a suggestion.
2. Review combined selected-period and All Time usage and the original IDs/sources.
3. Choose a display name and select one of the archived icons, where available. Each icon shows its app name and source IDs.
4. Confirm **Combine apps**.

All historical and future totals for the approved IDs are combined. Opening and switch events stay attributed to their original IDs, so unmerging restores each source’s totals. Original daily records and reset counters remain intact. A new, different ID still needs approval even if related IDs were previously combined. Preview confirmation checks that the selected groups have not changed in the meantime.

In **Apps → Merged groups**, select a group to review its members and the names and source IDs that unmerging will restore. Confirm **Unmerge group** to restore those identities and their usage, including usage recorded since merging. Unrelated groups can be unmerged independently; nested combinations are restored one level at a time. Combined peak days and active-day counts are calculated from the combined daily records.

## Keyboard tracking

**Devices → Keyboard** shows key presses and repeats separately by period for all keyboards, one keyboard, or a merged group. Native repeats are counted as received. For Ctrl, Alt, Shift, and Menu keys without native repeats, the updated collector estimates one repeat every 33 ms after a 500 ms delay and saves the total on release. For volume buttons that emit a stream of short presses, the collector recognizes the measured hold pattern and records one press followed by repeats. These counts do not send any keystrokes to applications. The heatmap uses physical key positions. Presses are assigned to an hour in the system time zone at collection, including an offset to distinguish repeated daylight-saving hours. The report uses hourly totals only. Choose a refresh interval from 1 to 3600 seconds in keyboard settings. A backup may wait for the next delivery if counts are pending. Names and groups can change without altering counts.

On Linux with systemd and logind, build the companion as your ordinary user and install it for the desktop account. Build verification used Rust 1.94. The build links to libinput for touchpad clicks. Install the libinput development package where your distribution ships it separately. The setup also requires `getfacl` and `setfacl` (typically provided by the `acl` package).

```bash
cargo build --release --locked --manifest-path collector/Cargo.toml
sudo sh collector/setup.sh install "$USER"
```

Sign out and back in after the first setup so DMS inherits access to the aggregate socket. Tracking starts automatically when DMS loads the plugin in a supported session. Use **Settings → Tracking & limits** to pause it. On a setup or permission error, check the companion installation and group membership, then use **Retry** on the Keyboard page. Wellbeing remains available wherever the DMS requirements are met.

Updating the DMS plugin uses DMS's normal Git update. If a Devices page reports that the companion needs an update, rebuild and rerun the setup command. Native disable and removal close the collector lease. Admin cleanup uses `sudo sh collector/setup.sh remove`. Cleanup preserves the archive and the host identity key so existing hardware IDs can survive a reinstall.

See the [technical report and manual checklist](docs/keyboard-v2-validation.md) for live acceptance.

## Device setup and connections

Open **Devices → Manage devices → Add device** to review unregistered hardware. The collector groups Linux interfaces before suggesting a device type. USB devices and 2.4 GHz receivers use their USB vendor and product IDs across ports. Bluetooth uses its vendor and product IDs when available, with its address as a fallback. Identical fingerprints appear once. Different connection identities stay separate unless you merge their saved devices.

Choose a name and type when adding a device. Edit can change either later. The chosen type controls which activity page shows the device, and switching back to Keyboard makes its earlier key counts visible again. Saved devices can merge with devices of the same type or be separated by linked identity. Keyboard, Pointing Devices, and Screens reports open from their saved device details. History stays associated with hardware when you merge or separate devices. Unmatched older history appears as an Unknown identity on its saved device.

The protocol-4 companion advertises support for pointing statistics. Open **Settings → Tracking & limits → Update device collector** to add that capability. Older protocol-4 companions still collect keyboard activity.

## Pointing Devices and Screens

**Pointing Devices** reports evdev clicks, buttons, estimated double clicks, scrolling, activity sessions, and raw mouse movement. Open **Mouse DPI** on the report to change each physical mouse's setting. Changing DPI recalculates every period from archived sensor counts. Touchpads use available kernel axis dimensions for estimated finger travel. On supported touchpads, one-finger taps count as left clicks and two-finger taps as right clicks.

**Screens** reports compositor output use, cursor movement, switches, and heatmaps. On Hyprland 0.57, use **Devices → Screens → Enable screen provider**. The build requires matching Hyprland development headers, a C++23 compiler, and pkg-config. Hyprland may ask you to approve loading the provider. Screens can be saved, renamed, and merged through **Manage devices**. Collection runs while the Digital Activity window is closed.

After setup, Digital Activity loads the existing provider automatically when DMS starts with device tracking enabled. Hyprland may still request approval according to its permission settings. If a Hyprland upgrade makes the provider incompatible, use **Enable screen provider** to rebuild it. See the [technical report and acceptance checklist](docs/peripheral-statistics-validation.md).

## Network

Open **Network** in the full Digital Activity window.

- **Overview** shows physical-interface totals, live RX/TX rates, observed-period average and peak rates, a traffic chart, and the top networks by attributed bytes.
- **Interfaces** shows physical and virtual links separately, including loopback, bridges, and VPN interfaces. Virtual traffic is excluded from the global total because the same traffic can pass through more than one interface.
- **Connections** combines connections with identical Wi-Fi SSID bytes. **New group** combines selected networks under a name and icon. Open a group to see its members, edit it, view its history, or ungroup it. Membership changes apply to past statistics and preserve each member's sessions.
- **History** shows Wi-Fi sessions with observed start and end, duration and attributed RX/TX. Filter by a network or group, or choose **All networks** for Wi-Fi sessions recorded on physical interfaces. Connection counts represent observed starts. A session already active when tracking begins still contributes measured duration and traffic.

Network uses Linux link counters and Wi-Fi association events while the plugin is loaded, including with the window closed. It runs as the desktop user and needs no device collector, NetworkManager, or packet capture. An SSID is stored locally when the kernel provides it, including in a JSON backup. Network records begin when the plugin first observes activity. Gaps and unsafe counter transitions appear as missing data. Connection history covers Wi-Fi associations. Ethernet activity is available in Overview and Interfaces.

## AI Activity

Open **AI** in the full Digital Activity window. It measures Codex and Claude Code use on this device from the agents' own local logs.

- **Overview** shows sessions, prompts, responses and tokens for the selected period, a history chart for any of those, the split by agent and a token breakdown (input, cache reads, cache writes, output) with the estimated API cost. Filter by agent or account.
- **Agents** shows each agent's totals and changes, a history chart for one or both agents, and the import status: last read, logs and records read, history coverage, and any excluded, skipped, unreadable or damaged input.
- **Models** ranks models by tokens or responses. Open a model to see its history, token breakdown, estimated API cost and the rates used.
- **Manage accounts** keeps accounts you add by hand (personal, company or other). An activity period assigns one agent's activity on its days to one account; periods of the same agent never overlap. **Unassigned activity** lists recent days no period covers, and **Assign** starts a period for them. Bills record a plan, dates, amount, currency and payer. A bill can start from a plan price of the account's agents (USD web list prices checked 2026-12-08: ChatGPT Plus, ChatGPT Pro 100/200/500, Claude Pro monthly or annual, Claude Max, Claude Ultra, formerly Max 20x); the price stays editable, and **Custom amount** keeps any amount and currency. **VAT** is off by default; on, it adds 20% to a plan price, or for a custom amount treats the amount as already including 20%, and shows the price before VAT, the VAT and the total. Bill totals are the amounts charged. These presets are not regional, app-store or tax advice. Bills never assign usage. Deleting an account removes its periods and bills; its usage stays and becomes unassigned.

**Estimated API cost (USD)** is what the counted tokens would cost at standard pay-as-you-go API rates published by OpenAI and Anthropic, as checked on 2026-12-08. It is not a bill, subscription spend, quota or saving. Each token type is priced once (reasoning is part of output). A range means a fact the logs do not record (how long a cache write is kept, or the prompt size of a calculated Codex response); **≥** means some tokens could not be priced, such as cache writes Codex does not report; **Not priced** lists models without a published rate or prompts larger than any published rate, with their share of tokens. Batch, priority, regional and data-residency rates are not applied.

Comparisons use amber for more use and blue for less, because neither is good or bad. Figures marked **calculated** come from older logs without per-response records: Codex logs from before per-response records (May to September 2026) only keep running token totals, so each change of the total counts as one calculated response. **Not reported** means the agent does not record that value; Codex never reports cache writes. Missing values are never shown as zero.

What is counted:

- A **session** is one started by a person; subagent and automatic review sessions are not sessions, but their responses and tokens count. A session counts once per period and filter.
- A **prompt** is a message typed by a person. Tool results, injected context and command wrappers are not prompts.
- A **response** is one model API response. Copies made by forks, subagents, compressed or archived logs count once.

Sources are `~/.codex/sessions` and `~/.codex/archived_sessions` (including `.zst` copies, which need Python 3.14's `compression.zstd` or the `zstd` command), other `~/.codex-*` homes, and `~/.claude/projects`. Only local sessions count: sessions from a remote host or an unknown client are excluded and counted in the import status. Files are only read; the plugin never changes agent logs or agent settings and installs no hooks. The archive keeps counts, token numbers, model names, client and reasoning-effort labels and dates only, with session and file identifiers stored as one-way digests. Prompts, replies, code, file paths, commands, tool output and credentials are never stored or exported. Account identifiers are not collected.

A low-priority companion (`helper/ai_import.py`) reads new and changed logs shortly after the plugin starts, every five minutes, when an AI page opens, and after a restore or clear. Unchanged files are skipped, so restarts and repeated imports never count anything twice. History stays in the archive after an agent deletes its logs.

## Archive, snapshots, and data controls

The archive lives at `$XDG_STATE_HOME/dms/plugins/wellbeingInsights/archive.sqlite3`, normally `~/.local/state/dms/plugins/wellbeingInsights/archive.sqlite3`. Catalog icons live in the adjacent `icons/` directory. Plugin updates preserve this state. No records expire automatically.

The plugin reconciles up to 92 days at activation, reconnect, and after local midnight. The Today screen-time total and app list read live DMS totals without starting Python; the weekly widget queries the archive and overlays today's live total. While usage changes, the archive batches an incremental write at most once every 15 minutes in the background; explicit exports, backups, and app detail queries can flush a pending batch. Completed-period snapshots are updated separately from regular Today writes. The plugin never opens DMS's BoltDB. Daily source counters and reset offsets remain authoritative; indexed app-day records support efficient queries.

Completed screen-time weeks, months, and years have persistent overall/per-app snapshots containing totals, coverage, peaks, active days, and trend buckets. Equivalent requests reuse those snapshots. Changed days, merges, undo, and restoration invalidate affected results. Identical imports do not rewrite unchanged daily counters or rebuild analytics. Backfill registers up to 32 dates and builds one period per helper operation, with foreground requests taking priority.

Current weeks/months use bounded daily reads. Current years and longer All Time views compose completed rollups and unfinished portions. Custom ranges are calculated on demand. Snapshot caches are rebuildable and are excluded from backups. Opening and switch reports read the indexed daily counts directly, including for groups and previous periods.

Open **Settings → Archive** in the window, or open DMS plugin settings. A compact status row shows connection and last sync. **Backups** groups save and restore actions; **Export CSV** has its own period controls. **Save backup**, **Restore backup**, and **Export CSV** open the DMS file browser with a suggested filename and matching extension filter. Cancelling returns focus to the originating control. **Advanced** contains the archive location, absolute-path entry, and archive deletion.

CSV has its own period/calendar selection inside Archive, initially seeded from the current Insights selection. Editing it never navigates to or changes Insights. Results and errors appear beside their operation. A missing sync timestamp in a catalog response does not erase the last known successful sync.

The available actions are:

- **Save JSON backup:** version-13 JSON includes AI Activity counts, accounts, activity periods and bills with their plan preset and VAT, Network history and groups, pointing aggregates, per-mouse DPI, screen aggregates, heatmaps, device ownership, Keyboard history, Wellbeing data, and icon assets. An existing destination is replaced atomically.
- **Restore JSON backup:** validates a separate candidate archive before replacement and first saves a complete recovery JSON backup. Versions 1–11 remain accepted and have no AI Activity; restoring one keeps the AI Activity already in the archive. A version-12 or 13 backup replaces AI Activity (version-12 bills keep their amounts and record no VAT), and history from agent logs that still exist is read again without double counting. Versions 1–10 have no Network history. Restoring versions 1–3 leaves keyboard history empty. Version 4 restores press history. Repeat history requires version 5 or later. Historical hold data is retained in version 8 or later. Legacy pointing identities require version 6. User-confirmed assignments and connection timing require version 7. Version-1 app identities are reconstructed. Older backups have no opening or switch history. Derived snapshots rebuild afterward.
- **Export selected period as CSV:** exports screen-time records with `date,kind,app_id,seconds,observed` and appends `canonical_id,app_name`. App rows retain original source IDs/counters for auditability; canonical fields show approved grouping. Formula-like text is escaped. `observed=0` identifies uncertain coverage.
- **Clear plugin archive:** confirmation deletes usage, catalog, combinations, Network records, AI Activity with its accounts and bills, snapshots, and managed icons. DMS history, agent logs and external/recovery backups are untouched. Earlier dates are excluded from reimport; today's usage can return on the next tracking sync. AI activity from before the clear is not read again.

The first helper operation upgrades schemas 1–12 to schema 13 transactionally after saving a private recovery copy in the archive directory. A failed migration rolls back. Rolling back to an older plugin requires restoring a matching earlier archive.

## Limits

- Deleted DMS history cannot be recovered without backups; catch-up is limited to the source's 92-day retention.
- A source reset caught between imports is segmented without losing the last saved contribution. Activity lost before a reset snapshot, or a reset that catches up between imports, cannot be reconstructed exactly.
- Event metrics are collected while DMS and tracking are running and the session is unlocked. A forced stop can lose a pending in-memory batch.
- Historical synthetic zeros do not prove tracking occurred. Observed dates do not prove uninterrupted tracking all day.
- Previously removed apps whose metadata was never captured may show a raw ID/generic icon. App metadata is based on available local desktop/AppStream information and may need manual review.
- Local PNG/SVG/WebP/JPEG/ICO/XPM icon files up to 1 MiB are preserved. Unresolved provider-only, missing, oversized, or unsupported icon assets use the live/generic fallback. Backups validate checksums and reject external/active SVG resources.
- DMS already combines applications that report the same raw ID; this plugin cannot separate historical usage that the upstream aggregate has already collapsed.
- Website activity and individual app sessions remain unavailable.
- AI Activity only knows what the agents write to their local logs. Claude Code logs omit background requests (titles and summaries) and probably the requests behind away summaries, and an interrupted reply keeps only its partial output count. Claude Code keeps transcripts for 30 days by default, so history older than its logs exists only if the plugin read it earlier. Codex history from before per-response records is calculated from running totals. Activity on other devices, in the cloud or in web chats is not included. See [the AI Activity validation](docs/ai-activity-validation.md) for measured differences.

## Verification

```bash
python3 -m unittest discover -s tests -v
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests -o -,txt
python3 tests/check_bridge.py
python3 tests/check_startup_ui.py --dms-source /path/to/dms/quickshell --common-source /path/to/dux-qml-common
python3 tests/check_network_ui.py --dms-source /path/to/dms/quickshell --common-source /path/to/dux-qml-common
python3 tests/check_peripheral_ui.py --dms-source /path/to/dms/quickshell --common-source /path/to/dux-qml-common
python3 tests/check_ai_ui.py --dms-source /path/to/dms/quickshell --common-source /path/to/dux-qml-common
python3 tests/check_resources.py --dms-source /path/to/dms/quickshell --common-source /path/to/dux-qml-common
qmllint --ignore-settings -W 0 -I "$DMS_QML_IMPORT_PATH" ./*.qml ./ui/v2_0_0_dev_19/*.qml
```

These checks use temporary archives and source-only DMS contracts. They do not load the live shell or use browser/screenshot automation. UI checks replace the AI importer with a stub so they never read your agent logs; `check_ai_ui.py` runs the real importer on invented logs from `tests/ai_fixtures.py`. `python3 -m tests.ai_parity` compares the importer with the independent reference counter on your own logs (read-only) in an archive under `XDG_STATE_HOME`, which should point at a temporary folder. The resource check performs 100 window open/close cycles and ten imports, reporting RSS/PSS and first/repeated frame timings. Source-only font/service fixtures and offscreen software rendering differ from a live desktop.

Measured offscreen results for 0.7.0: repeated dashboard frame median **13 ms** (previously 44 ms); full-window repeated frame median **58 ms** (previously 17 ms with preloading). Over cycles 20–100, RSS moved from **121,516 to 120,524 KiB**, with no monotonic growth in that sample. Releasing the full UI deliberately trades reopening work for lower retained memory. These are isolated measurements; the whole DMS process remained busy even with the plugin disabled. See the architecture document for methods, first-open timings, and limits.

Version 0.8.1's navigation/resource regression ran 100 open/close cycles and ten imports: warm full-window frames had a **67 ms median**; sampled RSS ranged from **115,028 to 116,160 KiB**. These are short offscreen samples, not proof of a long-term live-shell plateau. UI integration additionally covers Apps-local inspection/back, catalog scroll/state preservation, returning to merge previews, independent Archive/settings export selection, picker routing and local backup feedback. File-picker/confirmation chrome is stubbed in that fixture; actual host dialogs still need the manual checks below.

## Manual acceptance checklist

- [ ] Upgrade a v1.0.x installation and confirm the original screen-time history, groups, settings, and launcher still work.
- [ ] Leave existing windows open and restart DMS. Open a second window of an existing app and confirm one opening. Close it, reopen it, and confirm one more.
- [ ] Focus two windows of one app, then switch to another app and back. Confirm the first move adds no switch and the next two credit their destinations once each.
- [ ] Lock and unlock with windows open, then resume switching. Confirm unlocking adds no events and new events are recorded afterward.
- [ ] Switch metrics via the keyboard and pointer. Check today and a longer period, rankings and progress bars, app details, and the compact dashboard. Reopen the window and restart DMS to check persistence.
- [ ] In the dashboard tab, enter edit mode; add, remove, rearrange, and resize the activity widgets. Check Screen time and App switches together, change Top apps sorting, and verify the layout and sort survive a DMS restart. Check the weekly bars for missing and zero-activity days.
- [ ] Compare a tracked zero with a date before the upgrade. Check the chart gap, empty state, and unavailable comparison on the earlier date.
- [ ] Combine two apps with counts, inspect individual sources, separate or unmerge, and round-trip a v7 backup. Restore a v2 backup in an isolated profile and check that event history is unavailable.
- [ ] On a fresh profile, test the GitHub install, native DMS update and remove, and launcher visibility after removal.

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

### Network manual acceptance

Use a disposable archive for restore and clear checks.

- [ ] Open Network at narrow and wide widths. Check all four pages, desktop keyboard focus, dark and light themes, shared periods, and return to Wellbeing and Devices.
- [ ] Transfer a known amount of data with Wi-Fi or Ethernet. Compare the physical link counters and Network RX/TX, then repeat through a VPN or bridge and verify the virtual link has its own totals. Check idle, live, average, and peak rates.
- [ ] Switch between two access points sharing an SSID, then disconnect, reconnect, and join a different SSID. Check that a continuous roam stays in one session and that distinct SSIDs retain separate histories.
- [ ] Group two measured SSIDs, change the group icon or membership, then ungroup. Compare the historical totals for the group, each member, and All networks.
- [ ] Unplug and reconnect an adapter, suspend and resume, and restart DMS while associated. Check for counter spikes, duplicated connections, and gaps. Verify collection continues when the window closes.
- [ ] Restore a Network backup and a version-10 backup into the disposable archive. Clear the archive and check that previous Network data stays cleared as new measurements arrive.

### AI Activity manual acceptance

Save a backup first, and use a disposable archive for restore and clear checks.

- [ ] After installing, restart DMS and open **AI**. Check that the archive upgrade kept all Wellbeing, Devices and Network history and existing bills unchanged, and that a `before-schema-13-*.sqlite3` copy exists in the archive folder.
- [ ] Wait for the first read to finish (spinner beside the title). Compare today's Codex and Claude Code prompts with sessions you remember, and Agents → Import status with your log folders. Check the Claude Code limits note and the calculated label on older Codex periods.
- [ ] Use Codex or Claude Code for a few prompts, reopen AI after a minute and check that prompts, responses and tokens grew once. Restart DMS and check the totals do not change.
- [ ] Switch periods, agents and chart metrics at narrow and wide widths, in dark and light themes, with the keyboard. Check amber and blue comparisons and "Not reported" for Codex cache writes.
- [ ] Open Models, rank by tokens and responses, open a model, and return with Back and Escape.
- [ ] Add an account, assign an unassigned stretch, try an overlapping period for the same agent, add and edit a bill, then delete the account. Check the account filter and that totals with **All accounts** never change.
- [ ] Check **Estimated API cost** beside Tokens for Today, All time, each agent and an account; open a Claude and a Codex model and compare their rates with the pricing pages. Check that a model without a published rate shows **Not priced** and never $0.00.
- [ ] Add a bill from a plan price, change the amount, turn VAT on and off, save, reopen and save unchanged; check the total does not change. Add a custom receipt with VAT included. Check that an older bill keeps its name and amount.
- [ ] Save a version-13 backup and restore it into a disposable archive; restore a version-12 and a version-11 backup and check AI Activity and bill amounts. Clear the disposable archive and check old AI activity does not return.
- [ ] Watch CPU while the first read runs and while idle with the window closed.

Implementation details and measured results are in [the architecture document](docs/architecture.md).
