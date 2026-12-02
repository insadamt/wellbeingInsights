# Digital Activity device validation

This checklist verifies protocol-4 hardware detection, schema-9 migration, and native DMS device management. It uses the Rust collector, SQLite archive, and Quickshell UI fixture. Use a disposable archive when testing restore or clear.

## Manual test checklist

- [ ] Move a USB keyboard or mouse to another port. Confirm its saved name and history stay together and it stays out of Add device.
- [ ] Attach two units of one USB model. Confirm both contribute to one identity. Plug in a 2.4 GHz receiver and check that it appears as USB.
- [ ] Switch a dual-mode device between USB or receiver and Bluetooth. Confirm each connection can be added separately, then merge the two saved entries under a chosen name.
- [ ] Test a Bluetooth device that has valid model IDs and another that requires the address fallback. Disconnect and reconnect each device. Check the built-in keyboard and touchpad still appear with their previous identity and history.
- [ ] Try a mouse with media/keyboard interfaces and a keyboard with extra media controls. Confirm the mouse does not appear as a keyboard and the keyboard still captures its extra keys.
- [ ] Open a merged keyboard's activity and check the combined totals. Separate one linked identity, check both reports, and verify the all-keyboards total is the same. View pointing activity and verify its presence/last-seen time.
- [ ] At narrow and wide window widths check centered top navigation, the contextual sidebar, title-bar Back, and keyboard focus. Cancel an Add confirmation and verify the device still appears in the detections list.
- [ ] Upgrade a copy of a pre-version-9 archive and open its old devices. Confirm unresolved history stays under Unknown and the original totals remain. Round-trip a version-9 backup and reconnect to refresh availability.

The offscreen DMS fixture exercises compact rows, visible navigation, scoped activity, Back, editable Add and Edit confirmations, compatible merge candidates, and separation. The automated archive and collector tests cover transport fingerprints, immutable counters, migration rollback, competing legacy evidence, and archive backup and restore. Live hardware and compositor checks require a running DMS installation with the protocol-4 collector.
