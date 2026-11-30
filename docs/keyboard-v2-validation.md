# Digital Activity v2 Keyboard development report

This report covers the `2.0.0-dev.1` Keyboard increment and its manual acceptance criteria. It depends on the DMS 2.1.2 integration fixtures, the Rust collector checks, and the Python SQLite harness. The dashboard baseline is commit `1ddca80`. This increment is for local development.

## Implementation and compatibility

- Wellbeing, Devices, and the Settings gear open contextual DMS destinations. Existing Wellbeing reports, dashboard widgets, deep links, and archive actions keep their established entry points.
- The Linux companion starts on demand through a systemd socket. A dedicated service account reads eligible physical evdev nodes. Selected desktop accounts can connect to the aggregate socket. DMS and logind gate collection, and blank or unavailable session state fails closed.
- A source owns counts for each local calendar hour and physical key code. The collector sends fixed-cadence aggregate batches. SQLite stores counters and hourly coverage in the XDG archive, with an independent device catalog and reversible membership. Offset is part of the bucket key so a repeated local hour can be recorded separately.
- Migration to schema 4 creates a private SQLite recovery copy. Version 4 JSON backups include Keyboard history and groups. Restoring a v1–v3 backup leaves Keyboard history empty after writing a v4 recovery backup. The CSV action continues to export Wellbeing screen-time records.
- Native DMS removal closes collection when the plugin unloads and leaves the archive outside the checkout. The optional launcher uses `TryExec`, making it unavailable when the checkout is removed. The companion package and its access policy have separate admin setup and cleanup.

## Automated checks

| Check | Result |
|---|---|
| Python unittest discovery | 73 passed, including migration rollback, legacy backups, hour coverage, DST offsets, receipt replay, and device grouping |
| Rust unit tests | 5 passed, plus the synthetic throughput benchmark run separately |
| Rust release build and Clippy | Passed with locked dependencies |
| Release collector socket checks | Incompatible protocol, unavailable logind, and pre-handshake commands all rejected in an isolated socket pair |
| Qt test runner | 44 passed |
| Daemon bridge | Passed Wellbeing imports, caching, and action routing, plus Keyboard duplicate delivery, lock and resume, opt-out, backup barrier, and clear |
| DMS startup integration | Passed window and dashboard regressions, contextual navigation, device selection, and rendering seeded Keyboard reports |
| Native DMS CLI | Passed lockfile install, Git update detection and application, v3 history preservation, uninstall, launcher availability, and byte-for-byte archive retention after removal |
| Manifest and setup | DMS 2.1.2 schema, shell syntax, and udev rule validation passed |

The offscreen fixtures use DMS 2.1.2 source and shared widgets against Qt 6.12.1. They stub host dialogs, compositor behavior, and selected service contracts. The session tests use test input records or an unavailable isolated logind bus. Live hardware permissions, lock ordering, service activation, and power behavior are pending. Serial-less devices are tied to their physical path. Devices reporting the same serial are distinguished by port while both are connected.

## Resource measurements

Single Arch Linux samples on an Intel Core i7-1355U. The offscreen fixture uses software rendering, two seeded dates, 30 apps, 100 window opens and closes, and ten imports. The fixture ran without an installed companion. Process CPU is measured in the Quickshell process and excludes helper children.

| Offscreen measurement | Dashboard baseline | Keyboard v2 |
|---|---:|---:|
| First ready / rendered frame | 135 / 138 ms | 173 / 176 ms |
| Warm median ready / rendered frame | 56 / 59 ms | 54.5 / 57 ms |
| RSS at cycle 100 | 134,076 KiB | 131,464 KiB |
| PSS at cycle 100 | 99,020 KiB | 96,409 KiB |
| Quickshell CPU / elapsed at cycle 100 | 6.96 / 13.08 s | 7.00 / 13.14 s |

The optimized Rust test processed one million synthetic event classifications and 666,666 hourly counter increments in 110.6 ms, with 3,204 KiB RSS and 1,217 KiB PSS sampled in the release test process. These figures cover the counting path. The system service, D-Bus, udev, and hardware are outside that sample.

The SQLite workload generated 264,960 populated hourly key rows across 92 days and three keyboards in 276 batches. It added 13.0 MiB to the archive. Median batch time was 2.09 ms, with 0.64 s of total process CPU during ingestion. Median report times were 3.20 ms for Day, 1.69 ms for a filtered Week, and 206.39 ms for All Time. Process peak RSS was 32,228 KiB. Using compact internal source references reduced this fixture's archive growth from about 51.0 MiB and All Time report time from about 397 ms. Backup continues to use opaque device IDs.

## Manual acceptance checklist

Use an isolated test archive. Confirm installation and permissions on a supported Linux desktop before checking physical input.

- [ ] Install the development checkout and companion, sign in again if group access was newly granted, and verify automatic tracking while the window is closed.
- [ ] Confirm that only the service account can open the explicitly granted evdev nodes through its new ACLs. Confirm a desktop account outside the socket access group receives access denied and Wellbeing still opens.
- [ ] Connect a built-in, USB, and Bluetooth keyboard where available. Confirm separate identities, stable reconnects on the same hardware, and retention of disconnected history.
- [ ] Press a known set of letters, left and right modifiers, function keys, keypad keys, and media keys. Hold a key past the repeat delay. Verify one initial count, accurate per-key totals, and the media and additional key section. Firmware-handled keys require an evdev event to appear.
- [ ] Rename two keyboards, merge them, record more presses, then unmerge. Check that each physical keyboard recovers its original and recent counts and that the All keyboards total stays consistent.
- [ ] Exercise Day, Week, Month, Year, Custom, and All Time. Check comparisons, observed zeroes and gaps, device filtering, narrow window navigation, focus and hover counts, and both light and dark themes.
- [ ] Lock and unlock, switch away from the seat, and suspend and resume. Press test keys while inactive. Verify their counts do not change. Check that the collector holds no keyboard descriptors while suspended.
- [ ] Exercise missing service, denied socket access, incompatible service, no connected keyboard, and recovery through Retry. Check that disabling and enabling the DMS plugin and restarting DMS stop and restart the lease.
- [ ] Use DMS Update and Remove in the live shell. Verify device descriptors and the client close, the launcher is unavailable after removal, and reinstalling retains the archive. Remove the companion and verify removal of its socket, service, and device ACL grants.
- [ ] Back up and restore v4 data. Check timeline and grouping after restore. Restore a v3 backup and check the retained Wellbeing history and the v4 recovery copy. Verify CSV export and archive clear using a disposable archive.
- [ ] Profile the live collector and DMS while idle, during sustained typing, and during device churn. An abrupt process exit can lose an unacknowledged batch, so check orderly backup against the one-minute schedule.
