// Adapts Quickshell toplevels and DMS focus/lock state to lifetime-based activity tracking.
import QtQml
import Quickshell.Wayland
import qs.Services

ActivityTracker {
    id: root
    property bool tracking: false
    windows: ToplevelManager.toplevels
    ignoredAppIds: WellbeingService.ownAppIds ?? ["dev.duxlabs.shell", "com.danklinux.dms", "org.quickshell", "quickshell"]
    enabled: tracking && !IdleService.isShellLocked && !SessionService.locked && !SessionService.lockedHint
    focusedWindow: CompositorService.activeWindowForScreen(null, null, false)
}
