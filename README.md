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

## Dashboard, card and window

The **dashboard tab** starts with three tiles: **Today by the hour** (screen time, key presses, clicks, data and AI tokens on one time axis), **Top apps** and **Screen time, last 7 days**. Edit mode offers eight more: Screen time, App openings, App switches, Key presses, Clicks, Data, AI tokens, and Today and yesterday. A saved arrangement is never changed by an update. Every tile opens the page its figure comes from; an app opens its own page. Top apps has its own measure and sort options.

The **overview card** shows today's screen time and, when it is tall enough, the apps it went to.

The **window** has one sidebar with every page:

| Group | Pages |
|---|---|
| | Overview |
| Wellbeing | Screen time, Apps |
| Devices | Keyboard, Mouse & touchpad, Screens, Manage devices |
| Network | Traffic, Interfaces, Networks, Wi-Fi sessions |
| AI | Usage, Agents, Models, Accounts |
| | Settings |

**Overview** puts five sources on one time axis. Move the pointer along the bars to read all of them at one moment. Click a day or month to open it, or a row to open its page.

The sidebar shows only icons in a narrow window, and so do the actions in the header. A warning mark on a page means its source is not recording; the page says why and offers the fix. Opening the window always starts on today's overview, unless an app or a page was asked for. Closing it releases the interface; recording goes on in the background.

```bash
dms ipc call wellbeing-insights open
dms ipc call wellbeing-insights openApp APP_ID
dms ipc call wellbeing-insights openPage aiOverview
dms ipc call wellbeing-insights close
dms ipc call wellbeing-insights toggle
dms ipc call wellbeing-insights status
```

| Key | Action |
|---|---|
| D W M Y A | Day, week, month, year, all time |
| [ ] | Earlier, later |
| T | Today or the current period |
| Ctrl+Tab, Ctrl+Shift+Tab | Next, previous page |
| Ctrl+F | Search on pages that have one |
| Esc, Alt+Left | Back; Esc also closes sheets, the calendar and filters |

## Periods and comparisons

One period applies to every page: **Day**, **Week**, **Month**, **Year**, **All**, or a range. Click the date to choose another one; a click on a day, week, month or year applies at once. **7, 30 or 90 days** and **Range** are at the bottom of the calendar. The calendar follows DMS's first weekday.

**The period before is drawn behind every chart**: an outline where there was more, a line across the bar where there was less. The hour, day or month still running is dimmed.

**Settings → Appearance** shows every change, in the app, on the dashboard and on DMS's overview, either as a percentage (45%) or as a multiplier (1.45× or 0.55× as much). **Compare with** beside it chooses what a period that is still running is compared with:

| Choice | On Tuesday, this week is compared with | Answers |
|---|---|---|
| **Same point** (default) | The same days of last week, up to the same hour | Is it more or less than usual? |
| **Whole period** | All of last week | How close is it to last week's total? |

With **Whole period**, a total that has not reached the earlier one yet is grey, because it is not less, only not there yet. It turns red once it passes. Averages keep their colour. Finished periods are compared whole with whole either way.

A change only appears where both periods were recorded alike:

| Situation | What the page says |
|---|---|
| The period is still running, **Same point** | Compared with the same stretch of the one before: "by this time yesterday", "at this point last month" |
| The period is still running, **Whole period** | Compared with all of the one before: "in all of yesterday", "in all of last month" |
| Only whole days are known, **Same point** | Yesterday's full day, without a change |
| The one before was recorded only in part, or one of several AI agents has no logs that far back | Its figure and "only partly recorded", without a change |
| Nothing was recorded then | "Not recorded last month" |
| All time | Nothing |

DMS keeps one screen-time total per day, so the plugin notes the running total whenever it saves. Screen time is therefore compared "by this time yesterday" from the day after you install this version; apps keep their comparison for a week or longer. **Green is less and red is more on every page**, whether or not more is good.

A missing value is **—** or **Not reported**, never 0. Averages divide by recorded days.

A year ends with every day as a map; a week or longer ends with the usual hours of each weekday. Click a day to open it.

## Counting openings and switches

- **App openings** counts each new identifiable application window, including a second window of an already open app.
- **App switches** credits the destination when focus moves between distinct compositor app IDs. Switching windows of one app, focusing a DMS surface, and lock or unlock transitions do not add events. Existing windows and focus establish a baseline when tracking starts or reconnects.
- A recorded day can have **0** events. Dates with no observation appear as **—** or gaps, including screen-time dates from before event tracking started. Event averages use observed days and comparisons require observation on both sides.

## Permanent app identity and combinations

Each distinct DMS app ID gets a stable internal identity. Reusing the same ID after reinstalling continues its history. Different IDs always begin separately, including native, Flatpak, and AppImage variants.

The app catalog preserves last valid display names, original source IDs, available installation metadata, and actual copied icon files. Removing an app or its desktop entry does not erase captured metadata. Missing/generic metadata does not overwrite a saved name/icon. Capture runs on activation, new source IDs, and relevant desktop/icon changes, rather than rescanning every import.

**Apps** lists every app ever recorded with its total time and last use, the most used first; sort by last use or name instead. Choosing one opens it on the Screen time page. Search ignores accents and word order and also finds original names and IDs of combined apps.

**Combining never happens by itself.** **Duplicates** asks once for each app that was probably recorded several times, with how every entry was installed and how much it was used; **Keep apart** dismisses it. To choose apps yourself, use **Combine apps**, or **Combine** on an app's page. The sheet shows what the apps add up to, and lets you pick the shared name and one of their icons.

All past and future totals of combined apps are added up, while events and records stay attributed to their original IDs. **Combined** lists them; open one to rename it, change its icon, or separate a member, which gives that app back its own history. A new, different ID always needs approval. The helper refuses a change if the apps changed while the sheet was open.

## Keyboard tracking

**Devices → Keyboard** shows key presses and repeats separately by period for all keyboards, one keyboard, or a merged group. Native repeats are counted as received. For Ctrl, Alt, Shift, and Menu keys without native repeats, the updated collector estimates one repeat every 33 ms after a 500 ms delay and saves the total on release. For volume buttons that emit a stream of short presses, the collector recognizes the measured hold pattern and records one press followed by repeats. These counts do not send any keystrokes to applications. The keyboard map uses physical key positions. Presses are assigned to an hour in the system time zone at collection, including an offset to distinguish repeated daylight-saving hours. The report uses hourly totals only. **Settings → Save device counts every** sets how often counts are saved, from 1 second to 1 hour. A backup may wait for the next delivery if counts are pending. Names and groups can change without altering counts.

On Linux with systemd and logind, build the companion as your ordinary user and install it for the desktop account. Build verification used Rust 1.94. The build links to libinput for touchpad clicks. Install the libinput development package where your distribution ships it separately. The setup also requires `getfacl` and `setfacl` (typically provided by the `acl` package).

```bash
cargo build --release --locked --manifest-path collector/Cargo.toml
sudo sh collector/setup.sh install "$USER"
```

Sign out and back in after the first setup so DMS inherits access to the aggregate socket. Tracking starts automatically when DMS loads the plugin in a supported session. **Settings → Recording** pauses it, and shows what is wrong and how to fix it when nothing is recorded. Wellbeing remains available wherever the DMS requirements are met.

Updating the DMS plugin uses DMS's normal Git update. If a page reports that the collector needs an update, use **Settings → Device collector**, or rebuild and rerun the setup command. Native disable and removal close the collector lease. Admin cleanup uses `sudo sh collector/setup.sh remove`. Cleanup preserves the archive and the host identity key so existing hardware IDs can survive a reinstall.

See the [technical report and manual checklist](docs/keyboard-v2-validation.md) for live acceptance.

## Device setup and connections

Open **Manage devices → Add device** to add detected hardware; the button says how many new devices there are, and the sheet goes on to the next one. Hardware that belongs to a saved device, over another connection or on another computer, can go on with that device's history. The collector groups Linux interfaces before suggesting a device type. USB devices and 2.4 GHz receivers use their USB vendor and product IDs across ports. Bluetooth uses its vendor and product IDs when available, with its address as a fallback. Identical fingerprints appear once. Different connection identities stay separate unless you merge their saved devices.

Choose a name and type when adding a device. A click on a saved device opens a sheet to rename it, change its type, combine, separate or delete it. The chosen type controls which activity page shows the device, and switching back to Keyboard makes its earlier key counts visible again. Saved devices can merge with devices of the same type or be separated by linked identity. The Keyboard, Mouse & touchpad and Screens reports open from the chart icon of a saved device. History stays associated with hardware when you merge or separate devices. Unmatched older history appears as an Unknown identity on its saved device.

The protocol-4 companion advertises support for pointing statistics. Use **Settings → Device collector** to add that capability. Older protocol-4 companions still collect keyboard activity.

## Mouse, touchpad and screens

**Mouse & touchpad** reports evdev clicks, buttons, estimated double clicks, scrolling, how often and how long the devices were used, and raw mouse movement. Open **Mouse DPI** on the report to change each physical mouse's setting. Changing DPI recalculates every period from archived sensor counts. Touchpads use available kernel axis dimensions for estimated finger travel. On supported touchpads, one-finger taps count as left clicks and two-finger taps as right clicks.

**Screens** reports compositor output use, cursor movement, switches, and heatmaps. Its **Located clicks** are those whose place on a screen is known; Mouse & touchpad counts every click. On Hyprland 0.57, use **Enable** on the Screens page. The build requires matching Hyprland development headers, a C++23 compiler, and pkg-config. Hyprland may ask you to approve loading the provider. Screens can be saved, renamed, and merged through **Manage devices**. Collection runs while the Digital Activity window is closed.

After setup, Digital Activity loads the existing provider automatically when DMS starts with device tracking enabled. Hyprland may still request approval according to its permission settings. If a Hyprland upgrade makes the provider incompatible, use **Enable** again to rebuild it. See the [technical report and acceptance checklist](docs/peripheral-statistics-validation.md).

## Network

- **Traffic** shows what the physical links carried, in both directions, the speed now and at its peak, and the networks it went through. Virtual links are left out of the total, because the same traffic can pass through more than one interface.
- **Interfaces** lists physical links; virtual ones (loopback, bridges, VPN, containers) are folded away below. The quietest virtual links beyond forty are only counted.
- **Networks** lists Wi-Fi networks by name. **Group networks** adds several up under one name and icon; ungrouping gives each its own history back.
- **Wi-Fi sessions** shows when each network was connected, how long and with how much data, for all networks, one, or a group. A break of up to two minutes on the same network, such as a restart or a lost signal, does not end a session. A single day also shows on a clock.

Network uses Linux link counters and Wi-Fi association events while the plugin is loaded, including with the window closed. It runs as the desktop user and needs no device collector, NetworkManager, or packet capture. An SSID is stored locally when the kernel provides it, including in a JSON backup. Network records begin when the plugin first observes activity. Gaps and unsafe counter transitions appear as missing data. Connection history covers Wi-Fi associations. Ethernet activity is available in Overview and Interfaces.

## AI Activity

Open **AI** in the full Digital Activity window. It measures Codex and Claude Code use on this device from the agents' own local logs.

- **Usage** shows tokens, API cost, responses, prompts and sessions of the period, their history, the split by agent, and tokens by type with their cost.
- **Agents** puts the agents side by side on one time axis and one scale, and shows how much of their logs was read and what was left out. A click on an agent opens its own history.
- **Models** lists every model with its tokens, responses and cost, sortable by any of them. One model shows its history, tokens by type and published rates.
- **Accounts** compares what your accounts used, valued at API prices, with what they were billed. **× billed** leaves out bills from before an agent's first log, because their use is unknown. **Agents** in an account say on which days an agent ran under it; days no account covers are listed as **Not assigned**, and a click assigns them. Days of one agent never overlap between accounts.

A **bill** starts from a published plan price (USD web list prices checked 2026-12-08) or any other plan, covers a month, a year or other dates, and can record 20% VAT, added to a plan price or included in your own amount. **Add** on an account with bills repeats the last one from the day after it ended. Saved bills keep their exact amounts. They are records, not regional, app-store or tax advice, and never assign usage. Deleting an account keeps its usage, which becomes unassigned.

**Estimated API cost (USD)** is what the counted tokens would cost at standard pay-as-you-go API rates published by OpenAI and Anthropic, as checked on 2026-12-22. It is not a bill, subscription spend, quota or saving. Each token type is priced once (reasoning is part of output). A range means a fact the logs do not record (how long a cache write is kept, or the prompt size of a reconstructed Codex response); **≥** means some tokens could not be priced, such as cache writes Codex does not report; the note beside the cost lists models without a published rate and prompts larger than any published rate, with their share of tokens. When more than 5% of the tokens have no price, the page shows that share instead of a change. Batch, priority, regional and data-residency rates are not applied.

Figures marked **reconstructed** come from older logs without per-response records: Codex logs from before per-response records (May to September 2026) only keep running token totals, so each change of the total counts as one reconstructed response. **Not reported** means the agent does not record that value; Codex never reports cache writes. Missing values are never shown as zero.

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

**Settings** in the window, and the plugin's page in DMS's settings, show the same panel: what is being recorded, how changes are shown, and the archive with its size and first day. Each action reports its result in its own row.

The available actions are:

- **Back up:** one JSON file with everything: screen time and app events, the app catalog with its icons and combinations, keyboard, mouse and screen statistics with their devices and DPI, Network history and groups, and AI usage with accounts, activity periods and bills. It also carries the dashboard's measure, how often device counts are saved, how changes are shown and what they are compared with, and the arrangement of the dashboard tiles. The file is not encrypted. An existing file is replaced atomically, and the row shows when the last backup was saved.
- **Restore:** reads the whole file first and shows what it holds beside what is recorded now; a damaged file, another kind of file, or one from a newer version is refused there. Then it saves a complete backup of the present archive and replaces it. Settings and tiles come along unless you switch them off; a pause does not travel, so a restore never stops a recording. Versions 1–12 remain accepted. Files before version 12 have no AI usage, so the AI usage on this computer stays. Files before version 11 have no Network history, before 7 no device assignments, before 5 no key repeats, before 4 no keyboard, and before 3 no openings or switches. Agent logs that still exist are read again without double counting. **Undo** brings back the archive from before.
- **Export app usage:** asks for the days, then exports screen-time records with `date,kind,app_id,seconds,observed` and appends `canonical_id,app_name`. App rows retain original source IDs/counters for auditability; canonical fields show approved grouping. Formula-like text is escaped. `observed=0` identifies uncertain coverage.
- **Safety copies:** every upgrade and restore leaves a whole copy of the archive in its folder. The row shows how many there are and what they take, and deletes all but the newest.
- **Delete everything:** after a confirmation that offers a backup first, deletes usage, catalog, combinations, Network records, AI Activity with its accounts and bills, snapshots, and managed icons. DMS history, agent logs and external/recovery backups are untouched. Earlier dates are excluded from reimport; today's usage can return on the next tracking sync. AI activity from before the clear is not read again.

The first helper operation upgrades schemas 1–13 to schema 14 transactionally after saving a private recovery copy in the archive directory. A failed migration rolls back. Rolling back to an older plugin requires restoring a matching earlier archive.

### Moving to another computer

1. Install the same or a newer version of the plugin there; an older one refuses the file.
2. **Settings → Back up** on the old computer, copy the file, then **Restore a backup** on the new one. It is offered on the first day; do it before the computer is used, because a restore replaces what is recorded.
3. **Settings → Device collector → Install**, then **Manage devices → Add device**. Keyboards and mice get a new identity on every computer; under **Same device as** the saved one is already chosen when its name fits, and goes on with its history and DPI.

Screen time of both computers is added up, day by day, also when you move back: each computer's own total counts once. Other records are replaced by those of the backup, so two computers cannot be merged this way.

## Limits

- Deleted DMS history cannot be recovered without backups; catch-up is limited to the source's 92-day retention.
- DMS can lose up to two minutes in a crash or a suspend; the archive keeps what it had already heard. A source reset caught between imports is segmented without losing the last saved contribution. Activity lost before a reset snapshot, or a reset that catches up between imports, cannot be reconstructed exactly.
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
qmllint --ignore-settings -W 0 -I "$DMS_QML_IMPORT_PATH" ./*.qml ./ui/v2_0_0_dev_38/*.qml
```

These checks use temporary archives and source-only DMS contracts. They do not load the live shell or use browser/screenshot automation. UI checks replace the AI importer with a stub so they never read your agent logs; `check_ai_ui.py` runs the real importer on invented logs from `tests/ai_fixtures.py`. `python3 -m tests.ai_parity` compares the importer with the independent reference counter on your own logs (read-only) in an archive under `XDG_STATE_HOME`, which should point at a temporary folder. The UI checks click and type through every workflow; `check_startup_ui.py --only startup|manage` runs one of its two walks. The resource check performs 100 window open/close cycles and ten imports, reporting RSS/PSS and first/repeated frame timings. Source-only font/service fixtures and offscreen software rendering differ from a live desktop.

Offscreen, over 100 openings and ten imports, the window shows complete data 64 ms after a repeated opening and 282 ms after the first one (medians of five runs), and memory shows no steady growth. These are isolated measurements on one machine, not the live shell; the method and earlier results are in the architecture document.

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

### Interface

- [ ] Open the window from the dashboard, a tile, an app row, the card and the launcher. Each lands where it says; the launcher always on today's overview.
- [ ] Walk the sidebar with the pointer, with Ctrl+Tab, and with Tab and the arrow keys. The focus is always visible and the page follows it.
- [ ] Change the period with the keys and the calendar on several pages. The heading changes together with its figures, digits roll, and the next page keeps the period.
- [ ] Move along the overview's bars; every row reads the same hour. Click a day in a month, then go back with the arrows.
- [ ] Open each sheet (combine, device, DPI, network group, account, days, bill, export). Escape steps back, then closes; Save says what is missing while it is off.
- [ ] Shrink the window to its smallest size, switch to a light theme, and turn on reduced motion. No page name is cut off, header actions keep their icon and explain themselves on hover, and nothing moves with reduced motion.
- [ ] Set **Settings → Appearance → Compare with** to **Whole period**. Day, week, month and year name all of the period before on every page, the dashboard and DMS's overview; changes are grey below its total, red above it, and averages stay green or red. A finished period reads the same with both choices.
- [ ] On the day after installing, check that today's screen time is compared "by this time yesterday" on Overview, Screen time and the dashboard, with the same figure on all of them. On the first day it names yesterday's full day.
- [ ] Open a month whose predecessor was only partly recorded. It says so and shows no change; a month without any predecessor says "Not recorded".
- [ ] Add the new tiles in dashboard edit mode; your earlier arrangement is unchanged.
- [ ] Minimise and restore keeps the view; closing releases the interface.
- [ ] Names/icons survive uninstalling after capture; new source IDs remain separate until approved.
- [ ] Combine a suggested pair and dismiss another with **Keep apart**. Choose apps yourself, pick an icon, and check it persists. Separate a member and check that both histories return.
- [ ] Check combined daily peaks, active days, shares, and whole-previous-period deltas.
- [ ] Verify snapshots update after late imports, resets, first-weekday changes, merge/undo, and restoration.
- [ ] Back up/restore version-2 metadata/icons, restore a legacy backup, export CSV, and clear only an isolated archive.
- [ ] Restore a backup in an isolated profile: the sheet shows the figures of both sides, settings and tiles follow, **Undo** brings the old archive back, and a file that is no backup is refused. Use both profiles on one day and move back: that day is the sum of both, and no other day grows.
- [ ] Check idle CPU and memory across repeated dashboard/window use with the process monitor closed.
- [ ] Confirm launcher behavior, background archiving, DMS limit settings/notifications, and offline saved history.

### Network manual acceptance

Use a disposable archive for restore and clear checks.

- [ ] Transfer a known amount of data with Wi-Fi or Ethernet. Compare the physical link counters and Network RX/TX, then repeat through a VPN or bridge and verify the virtual link has its own totals. Check idle, live, average, and peak rates.
- [ ] Switch between two access points sharing an SSID, then disconnect, reconnect, and join a different SSID. Check that a continuous roam and a break of less than two minutes stay in one session, that a longer break starts another, and that distinct SSIDs retain separate histories.
- [ ] Group two measured SSIDs, change the group icon or membership, then ungroup. Compare the historical totals for the group, each member, and all networks.
- [ ] Unplug and reconnect an adapter, suspend and resume, and restart DMS while associated. Check for counter spikes, duplicated connections, and gaps. Verify collection continues when the window closes.
- [ ] Restore a Network backup and a version-10 backup into the disposable archive. Clear the archive and check that previous Network data stays cleared as new measurements arrive.

### AI Activity manual acceptance

Save a backup first, and use a disposable archive for restore and clear checks.

- [ ] After installing, restart DMS and open **AI**. Check that the archive upgrade kept all Wellbeing, Devices and Network history and existing bills unchanged, and that a `before-schema-14-*.sqlite3` copy exists in the archive folder.
- [ ] Wait for the first read to finish (spinner beside the filters). Compare today's Codex and Claude Code prompts with sessions you remember, and Agents → Logs read with your log folders. Check the note on Claude Code and the reconstructed mark on older Codex periods.
- [ ] Use Codex or Claude Code for a few prompts, reopen AI after a minute and check that prompts, responses and tokens grew once. Restart DMS and check the totals do not change.
- [ ] Switch periods, agents and chart metrics at narrow and wide widths, in dark and light themes, with the keyboard. Check green and red comparisons and "Not reported" for Codex cache writes.
- [ ] Open Models, sort by tokens, responses and cost, open a model, and return with Back and Escape.
- [ ] Add an account, assign a stretch from **Not assigned**, try overlapping days for the same agent, add a bill, repeat it with **Add**, edit it, then delete the account. Check the account filter and that totals with **All accounts** never change.
- [ ] Check **API cost** beside the tokens for today, all time, each agent and an account; open a Claude and a Codex model and compare their rates with the pricing pages. A model without a published rate shows **—**, never $0.00.
- [ ] Add a bill from a plan price, change the amount, turn VAT on and off, save, reopen and save unchanged; check the total does not change. Add a custom receipt with VAT included. Check that an older bill keeps its name and amount.
- [ ] Save a version-13 backup and restore it into a disposable archive; restore a version-12 and a version-11 backup and check AI Activity and bill amounts. Clear the disposable archive and check old AI activity does not return.
- [ ] Watch CPU while the first read runs and while idle with the window closed.

Implementation details and measured results are in [the architecture document](docs/architecture.md).
