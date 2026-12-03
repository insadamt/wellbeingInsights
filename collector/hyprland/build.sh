#!/bin/sh
# Builds the optional per-user screen provider against the matching Hyprland SDK.

set -eu
source_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
destination=${1:-"${XDG_DATA_HOME:-$HOME/.local/share}/digital-activity/hyprland-screens.so"}
pkg-config --atleast-version=0.57.0 hyprland
mkdir -p "$(dirname -- "$destination")"
temporary=$(mktemp "${destination}.XXXXXX")
trap 'rm -f "$temporary"' EXIT
# The SDK exports each include flag as a separate compiler argument.
${CXX:-c++} -std=c++23 -O2 -fPIC -shared -Wall -Wextra -Wno-unused-parameter \
    $(pkg-config --cflags hyprland) "$source_dir/screens.cpp" -o "$temporary"
chmod 700 "$temporary"
mv -f "$temporary" "$destination"
printf '%s\n' "$destination"
