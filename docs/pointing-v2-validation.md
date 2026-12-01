# Digital Activity v2 device setup validation

This report covers user-confirmed device assignments, collector approval, schema-7 migration, and remaining acceptance checks. It depends on the Linux systemd/logind collector, udev metadata, the Python SQLite archive, and native DMS 2.1.2 components.

## Implementation and compatibility

Add device is available from Keyboard and Pointing Devices. The setup lists physical connections with expandable input sources, suggested types, status, and existing assignments. Users choose a name and type, add independently, or merge into an existing device. Device management edits names and types, merges saved devices, and separates selected connection sources.

The Rust protocol-3 collector starts with no approved keyboard readers. The archive supplies source approvals after discovery. Existing schema-6 devices migrate as approved and new sources wait for confirmation. Type changes and assignments pass through the collector barrier before configuration resumes. Immutable source counts survive all presentation changes.

USB source IDs distinguish interfaces with stable USB interface numbers. Parent connections group related interfaces for explicit selection. A shared receiver can contain independently assigned sources. Names and matching evidence remain suggestions. A USB connection can be identified as a 2.4 GHz dongle during setup, with receiver availability and peripheral power distinguished in its details.

Continuous observations retain their detected start. Observed reconnects establish Connected since. Observation gaps establish Detected since and preserve the last known connection. Locked, paused, stopped, or unavailable collection produces Status unavailable. Version-7 backups preserve names, mappings, connection observations, and existing history. Restored presence is unavailable until the current collector observes it. Backup versions 1–6 remain supported.

## Automated verification

- 85 Python tests passed, including pending approvals, type corrections, source count preservation through merge and separation, connection gaps, explicit dongle mode, version-7 backup validation, older restore compatibility, and schema-6 migration rollback.
- Nine regular Rust tests passed. They cover explicit reader approvals, distinct receiver interfaces, stable event-node reconnects, seat isolation, keyboard counters, immutable delivery, and session guards. The live metadata check was also run separately. The synthetic throughput benchmark remains excluded.
- Release build, Clippy, socket handshake checks, 44 Qt results, and the daemon bridge passed.
- Native offscreen DMS forms passed add, name, edit/type correction, merge assignment, separation, timing retention, and destination continuity alongside the existing navigation and report checks.
- The isolated native DMS CLI test passed Git install, update, removal, and archive retention.
- The live metadata check identified the Beken mouse's related keyboard and pointer interfaces, the HP keyboard interfaces, the built-in keyboard, and the touchpad. That check opened no input event readers.

## Manual test checklist

- [ ] In Settings → Tracking & limits, update the collector and authenticate. Confirm the protocol-update message clears and existing approved keyboards resume tracking.
- [ ] Open Keyboard → Add device and Pointing Devices → Add device. Review names, status, suggested type, existing assignments, and expandable interfaces.
- [ ] For the Beken mouse, select all its related keyboard and pointer sources and merge them into the intended Mouse device. Confirm it stops adding new keyboard counts.
- [ ] Switch the mouse through USB, 2.4 GHz dongle, and Bluetooth. Merge each connection into the same device and verify names, per-connection timing, and reconnect behavior. Identify the receiver connection as a dongle during setup.
- [ ] Connect a previously unseen keyboard. Confirm its input adds no new counts while pending, then approve it and check normal and media-key counts. Test independently selected interfaces where a receiver exposes multiple devices.
- [ ] Rename and merge devices, then separate a connection. Verify original source counts remain available, and type corrections affect future collection.
- [ ] Lock/unlock, pause/resume, and restart DMS. Verify unavailable status during observation gaps, honest Detected since labels, and retained last-known timing.
- [ ] Check a narrow window, both themes, keyboard focus, Back/Escape, and error feedback. Cancel setup without changing assignments.
- [ ] In a disposable profile, round-trip a version-7 backup and restore an older backup. Verify assignments, history, and unavailable status until fresh observation.

Physical switching between mouse connection modes, real authentication, and visual acceptance remain manual. The collector update requires administrator authentication through the Settings setup action.
