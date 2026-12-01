# Digital Activity v2 Pointing Devices validation

This report covers the pointing inventory, archive migration, and remaining live checks. The feature uses the existing Linux systemd/logind collector, udev metadata, Python SQLite archive, and DMS 2.1.2 components.

## Implementation and compatibility

Devices → Pointing Devices shows mice, touchpads, and their current connection status. The existing device controls rename physical devices and groups, merge any two or more pointing devices, and unmerge them while preserving each source and its label. Hotplug uses the same device watch and seat authorization as Keyboard. Pointing detection reads device metadata and sends the inventory through the existing socket. Older collectors can still supply Keyboard statistics. Update the companion to enable the pointing inventory.

The existing host key signs the device fingerprints. Identities survive reconnects when the device reports the same hardware evidence. Serial-less USB devices may acquire a new identity on another port. A device that reports the same evidence as another device can share its identity. Schema 6 preserves prior history and adds the pointing catalog and groups to version-6 backups. Restores accept versions 1–5.

## Automated results

| Check | Result |
|---|---|
| Python archive suite | 79 passed, including schema-5 upgrade, rename, merge, unmerge, backup, and restore |
| Rust collector | 8 tests passed, including pointing type classification, seat isolation, same-device deduplication, and stable identity across event node changes |
| Rust release build and Clippy | Passed with locked dependencies |
| Release collector socket checks | Passed isolated handshake and authorization rejection checks |
| Qt tests and offscreen DMS 2.1.2 | 44 Qt results passed. The DMS fixture rendered both device types and exercised merge, rename, unmerge, and destination continuity |
| Collector bridge | Passed simulated hotplug, saved device retention while disconnected, lock, and reconnect |
| DMS CLI | Passed isolated Git install, update, removal, and archive preservation |

## Manual test checklist

- [ ] Update the companion using the [README setup command](../README.md#keyboard-tracking). In DMS, open **Devices → Pointing Devices** with a built-in touchpad, a USB mouse, and a Bluetooth mouse where available. Confirm each is labeled with the expected type and connected status.
- [ ] Leave the page open while disconnecting and reconnecting each external device. Confirm the row changes status without duplication and retains its name. For a USB device with no serial, reconnect it to the same port.
- [ ] Rename a mouse and a touchpad, merge them, rename the group, and check that the group stays Connected while one member is connected. Restart DMS, then unmerge and verify both names and types.
- [ ] Lock and unlock, then pause and resume device tracking. Confirm connection status is unavailable while detection is paused and refreshed afterward. Verify the Keyboard page and an existing keyboard report still work.
- [ ] Check tab focus, status text, and management actions in a narrow window and in both DMS themes.
- [ ] On a disposable profile, round-trip a version-6 backup. Confirm names, device types, and groups survive, and connection status reflects the current hardware.
