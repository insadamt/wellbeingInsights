# Changelog

## Unreleased

- Rebuilt the window: one sidebar with every page and one period shared by all of them, replacing tabs, section rail and per-page toolbars. Keys for periods and pages, and a page that follows the keyboard focus.
- New **Overview**: screen time, key presses, clicks, network data and AI tokens on one time axis, read together at any hour, day or month.
- Every chart draws the period before behind its bars. Years end with a map of every day, longer periods with the usual hours of the week. Years are always monthly.
- New setting **Show changes as**: every change badge in the app, on the dashboard and on DMS's overview reads as a percentage (45%) or as a multiplier (1.45×, 0.55×), instead of a mix of both.
- Figures are written out in full: a change of 1,250× or 124,900%, a share of 0.03% and a cost of $0.004, without ">", "<" or "≥" in front. API costs always show their full range, and the note beside them says what is not priced.
- New setting **Compare with**: a period that is still running is compared with the same stretch of the one before, or with all of it. Against a whole period, a total stays grey until it gets there.
- Comparisons use green for less and red for more on every page, AI included. A period that is still running is compared with the same stretch of the one before; screen time too, from the day after the update. A period that was recorded only in part is compared with what was recorded; one without any record says "Not recorded".
- Wi-Fi sessions that a restart or a short loss of signal had cut into pieces are shown as one session when the break is two minutes or less.
- Forms and confirmations are side sheets that say what is missing. Dates are chosen in one click. Adding a bill repeats the last one from the day after it ended.
- Tables sort by any column, keep figures aligned, and drop columns by importance in a narrow window. Models list their API cost.
- API prices for Claude Opus 5.6, Claude Sonnet 5.6 and GPT-6.3 Astra. Their past use is priced too.
- Apps list total time and last use, and open on the Screen time page. Duplicates ask once per app, with how each entry was installed and how much it was used.
- Tracking and archive settings are one page, also shown in DMS's settings, with what is recording and what is wrong.
- Dashboard: new tiles for today by the hour, key presses, clicks, data and AI tokens; every tile opens its own page (`openPage` over IPC). Saved arrangements are kept.
- Agents are drawn side by side on one time axis and one scale. Accounts are weighed only against bills from days whose use is known.
- Overview and the AI pages need up to a third less work per report: one pass over the AI records instead of three, and no scan to find an agent's first and last day.
- AI reports answer up to three and a half times faster, and the interface list no longer sends every past virtual interface.
- Renamed pages: Pointing is now Mouse & touchpad, Sessions is Wi-Fi sessions.
- Movement explains changes: digits roll, bars grow and reshape in place, the sidebar marker and segment thumb slide, pages and sheets glide in. All of it stops with reduced motion.
- Each chart moves on one shared animation instead of several per bar, which halves the memory the richer first page adds.
- The helper loads only the code a request needs; today's report takes about half as long, and a day in Overview about a quarter less.
- Overview reuses its last report for up to a minute while nothing new has been recorded, so reopening it or coming back starts no helper.
- Screen time is no longer counted twice when DMS stops without saving its last minute, as in a crash or a suspend. Days that earlier versions had counted twice are put right with the first full import, wherever DMS's own history proves it.
- Moving an archive to another computer, and back, counts every computer's screen time once. Before, a day on which the new computer was used longer lost the old one's time, and coming back doubled every day of the last three months.
- Restore shows what a backup holds beside what is recorded now before it replaces anything, and says why a file cannot be used. A backup also carries the dashboard's measure and tiles, how often counts are saved and how changes are shown, and Settings shows when the last one was made. A lost icon file no longer makes a backup unusable.
- A restore can be undone from its row. Settings also shows the safety copies that updates and restores leave behind, and deletes the older ones.
- The first day on a computer offers to restore a backup.
- Adding a device can go on with a saved one's history, already chosen when the name fits, and offers the next new device right away. A mouse keeps its DPI under a new identity.
- Restoring a large archive is about a third faster, and no longer stops after thirty seconds on a slow computer.
- “Recorded since” in Settings is the first day anything was recorded, not the first empty day DMS lists.
- Tables show their header while they load, so rows no longer jump down.
- Icons of web apps are saved like all others, so they stay after the app is removed and travel with a backup.
- In a medium-wide window the filters no longer run out of the right edge; they take a second row. Model, agent and page names keep their full length and the least important column leaves first. Keys too small for their name are drawn without it.
- App icons that would vanish into the theme get a contrasting plate. Dates under the small trend chart no longer run into each other.
- Right-to-left languages mirror the whole interface; light themes, reduced motion and windows down to 420 pixels are covered.
- Added AI Activity for Codex and Claude Code on this device: sessions, prompts, responses, tokens and models by period, agent and account, read from the agents' local logs without changing them. Reconstructed history and unreported values are marked; prompts and replies are never stored.
- Added manual AI accounts with dated activity periods and bills. Unassigned activity stays unassigned, and deleting an account keeps its usage.
- Archive schema 12 and version-12 backups add AI Activity; version-11 and older backups remain accepted and keep existing AI Activity on restore.
- Added an estimated API cost in USD beside total tokens in AI Overview and model detail: what the counted tokens would cost at the standard pay-as-you-go API rates published on 2026-12-22, not a bill or subscription spend. Unknown models, unpriced prompt sizes and unreported token types are named as not priced beside the estimate, never shown as zero.
- Bills can start from an editable USD list price for ChatGPT Plus/Pro and Claude Pro/Max/Ultra plans of the account's agents, and can record optional 20% VAT (added to a plan price, or included in a receipt amount). Saved bills keep their exact values.
- Archive schema 13 and version-13 backups add the bill's plan preset and VAT to `ai_bills`; version-12 backups remain accepted and their bills restore with no VAT recorded.

- Added Network alongside Wellbeing and Devices, with physical-interface RX/TX totals, live and historical rates, interface history, and Wi-Fi sessions.
- Added reversible Wi-Fi groups and version-11 archive migration and backup support. Virtual interface counters stay outside the default global total.

- Added user-confirmed device setup, shared source assignments, connection timing, and explicit add, merge, edit, and separate controls.
- New keyboard interfaces require approval through collector protocol 3. Schema-7 migration preserves existing approved devices and histories.

- Added the Pointing Devices page with mouse and touchpad detection, live connection status, persistent names, and reversible groups.

- Added confirmed deletion of individual keyboard devices and their history.

- Exclude mouse keyboard interfaces from keyboard statistics and clarify the built-in keyboard label.

- Track physical key presses and auto-repeat events separately.

- Added a configurable keyboard statistics refresh interval, including one second.

- Added Wellbeing, Devices, and Settings navigation with contextual pages.
- Added physical Keyboard statistics, period comparisons, device grouping, and an extended heatmap.
- Added an optional systemd collector companion and version-4 archive backups with hourly keyboard counts.

- Added editable Today total, Top apps, and seven-day activity dashboard widgets, with sort options for Top apps.
- Added independent Screen time and App switches widgets and an Activity comparison widget; improved compact sizing and app rows.
- Dashboard widgets use native DMS card styling and theme colors.
- Fixed the App openings widget and the screen-time overview card to their own metrics and balanced dashboard spacing.
- Improved dashboard value and list readability at compact and expanded widget sizes.
- Added an independent screen-time, openings, or switches selector to the Top apps widget.

## 1.1.0

- Renamed the plugin and desktop window to **Digital Activity**. The plugin ID, IPC target, and user data location stay the same.
- Added event-driven app openings and switches, a persistent metric picker, and count-based reports, rankings, charts, and independent coverage.
- Integrated event history with app identities, group changes, and version-3 SQLite and JSON backups. Upgrades and older backups preserve screen time and keep prior event history unavailable.
- Changed the installer to use a GitHub checkout so DMS can manage plugin updates. The optional desktop launcher keeps its existing entry ID.
