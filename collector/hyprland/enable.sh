#!/bin/sh
# Builds and loads the screen provider for the current user and compositor session.

set -eu
source_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    printf '%s\n' 'Start a Hyprland session before enabling the screen provider.' >&2
    exit 1
fi
provider=$("$source_dir/build.sh")
hyprctl plugin load "$provider"
