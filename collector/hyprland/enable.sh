#!/bin/sh
# Loads the per-user screen provider in Hyprland, building it only during explicit setup.

set -eu
source_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    printf '%s\n' 'Start a Hyprland session before enabling the screen provider.' >&2
    exit 1
fi
provider="${XDG_DATA_HOME:-$HOME/.local/share}/digital-activity/hyprland-screens.so"
if [ "${1:-}" = "--load-existing" ]; then
    [ -f "$provider" ] || exit 1
else
    "$source_dir/build.sh" "$provider" >/dev/null
fi
exec hyprctl plugin load "$provider"
