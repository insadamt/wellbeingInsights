// Shared dashboard surface; depends on DMS semantic theme colors and the native card contract.
import qs.Common
import qs.Modules.DDash.Overview

Card {
    color: Theme.blend(Theme.surface, Theme.surfaceText, 0.08)
    border.width: 0
}
