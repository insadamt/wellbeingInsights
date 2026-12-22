# Pointing Devices and Screens

This report covers the two device reports, their collector boundaries, and deployment checks. Pointing Devices, which the window now calls Mouse & touchpad, depends on the Digital Activity evdev companion. Screens depends on a provider built against the running Hyprland SDK. Both use the existing DMS daemon, report periods, and local SQLite archive.

## Collection and estimates

- Pointing Devices reads approved evdev nodes in the active, unlocked session. Mouse motion is the sum of relative sensor displacement magnitudes per input frame. The report converts those counts using the current DPI for each physical mouse, including each member of a merged device. The slider spans 100–32,000 DPI and starts at 800. Mouse meters are estimates based on that setting.
- A double click is a nonoverlapping pair of presses of the same button on the same open reader within 500 ms. Sessions span input through the following five-second inactivity window. Collection pauses, disconnection, and event loss end the current session. In a combined report, simultaneous sessions and active time are summed across contributing readers. Date-range reports include the portions of sessions that overlap the selected dates.
- One high-resolution wheel step is 120 evdev units. A high-resolution axis suppresses its companion legacy events. For supported touchpads, Pointing Devices uses libinput for button counts, including one-finger left clicks and two-finger right clicks. Touchpads without libinput tapping support retain hardware button counts. When the kernel supplies contact-axis resolution, single-finger travel uses that resolution and two-finger centroid travel estimates scrolling at one step per 5 mm. Compositor tap-to-click is included in Screens when Hyprland emits the click.
- Screens reads the compositor's logical cursor and monitor events, with a one-second inventory and power-state heartbeat. Cursor switches follow the cursor's output and focus switches follow the compositor's focused output. Active usage credits the focused display for five seconds after session input. Active cursor time credits the display under the cursor after movement or a click, while presence counts the time the cursor occupies a cell even when stationary.
- Screen paths are split at output and cell boundaries. Logical extents include scale. EDID dimensions and orientation provide per-axis meter conversion where available. Physical distances are estimates. Mirrored outputs report connection and power, with cursor activity attributed to the interactive output. Display identities prefer a usable EDID serial and fall back to the connector and model.
- The compositor provider sends events only to the per-user collector socket. Input positions exist in memory while the collector builds hourly counters and 12 × 8 daily heatmaps. It stores aggregate cells without cursor paths, key values, window identities, or screenshots. Event gaps reset the input baseline. Connection and power timing across interruptions is limited to observed intervals.

## Storage and compatibility

Schema 10 transactionally extends the ownership tables and creates separate pointing and screen aggregates. It makes a private recovery copy before changing a schema 1–9 archive. Version 10 backups include the aggregates and DPI settings. Restoring an earlier backup starts the new measurements without coverage. Existing keyboard and Wellbeing history retains its original periods and ownership. Backup, restore, and clear coordinate both collectors with the daemon's serialized archive queue.

Pointing statistics require the updated protocol-4 companion. A previous version of the protocol-4 companion can still serve Keyboard. Hyprland 0.57 screen collection requires loading the provider through **Devices → Screens → Enable screen provider** or the matching per-user build. Hyprland distributes its plugin ABI with the compositor. The build checks that the SDK is installed, and loading checks the running build hash.

## Verification

| Check | Result |
|---|---|
| Python archive and collector-model tests | Passed, including schema-9 migration, older backups, receipt replay, per-mouse DPI, all periods, mixed-scale and rotated geometry, clicks, switches, heatmaps, ownership, and backup/restore |
| Rust tests, Clippy and release build | Passed with locked dependencies |
| Collector socket checks | Passed incompatible, unauthenticated, and unavailable session handling |
| Qt and offscreen DMS | Passed report selectors and rendering, device management routing, and the existing Keyboard and Wellbeing bridge and startup checks |
| Nested Hyprland | Built, loaded and unloaded the provider, observed compositor output metadata, cursor movement and a localized Wayland pointer click, verified virtual display hotplug, and flushed aggregate duration and heatmap cells |

## Manual test checklist

Use a disposable archive for restore and clear checks.

- [ ] Update the device collector and enable the screen provider. Close Digital Activity, generate input, reopen it after a collection interval, and verify the new counts and durations.
- [ ] Save a mouse and a touchpad through **Manage devices**. Verify their types and connection indicators. Unplug and reconnect each available USB or Bluetooth device and confirm it keeps its saved name and history.
- [ ] Click left, right, middle, and every extra mouse button. Compare the dynamic counts. Test a pair under 500 ms, two presses farther apart, and repeated pairs. Tap once with one finger and once with two fingers. Verify Left and Right increment once each. Press a physical button and confirm it adds one click. Check that two-finger scrolling leaves the click total unchanged.
- [ ] Scroll one step and then several partial steps vertically and horizontally on a high-resolution device. Check that legacy companion events add no duplicate steps. Exercise two-finger touchpad scrolling in all supported directions.
- [ ] Make two short input bursts less than five seconds apart and a third after five seconds. Compare active time, session count, average, longest duration, and clicks per active minute.
- [ ] Change a saved mouse's DPI from 800 to 1,600. Check that historical mouse distance halves across periods and persists after restarting DMS. Confirm virtual cursor distance stays the same.
- [ ] Connect two displays with different scales or orientations. Verify mode, refresh, dimensions, scale, orientation, and persistent identity. With focus following the mouse disabled, cross the boundary and check that only the cursor switch increments. Then change focus separately.
- [ ] Click known cells on each display, move through adjacent cells, and leave the pointer still on one cell. Check the click, movement, and presence heatmaps, including a rotated output and both DMS themes.
- [ ] Power off one display, wake it, and then disconnect it. Compare connected, screen-on, focused, active usage, and active cursor durations. Check missing EDID dimensions produce unavailable physical distance where applicable.
- [ ] Test Day, Week, Month, Year, All time, and Custom across both pages. Change the trend and screen distribution metrics. Search for a display by its connector in Manage devices, merge matching device types, then separate a member and compare its original history.
- [ ] Check narrow and wide windows, title-bar Back, keyboard navigation, and existing Wellbeing and Keyboard reports. Lock, suspend, and resume the session, then verify that cursor and physical input counts did not accumulate while locked.
- [ ] Back up and restore the new data in the disposable archive. Check DPI, saved devices, historical metrics, and heatmaps. Restored connection states should remain unavailable until the corresponding collector observes them.
