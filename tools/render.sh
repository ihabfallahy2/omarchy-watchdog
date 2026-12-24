#!/bin/bash
# Renders a QML scene that uses the shell's own components, without a screen and without
# touching the running bar:  tools/render.sh <scene.qml> <out dir> [NAME=value ...]
# The scene gets its environment from the extra arguments. Set THEME to a theme folder to
# draw with its colours.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
scene=$(realpath "$1"); out=$(mkdir -p "$2" && realpath "$2"); shift 2
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
for item in "${OMARCHY_PATH:-/usr/share/omarchy}"/shell/*; do
  [[ ${item##*/} == shell.qml ]] || ln -s "$item" "$work/"
done
ln -s "$repo" "$work/plugin"
cp "$scene" "$work/shell.qml"
export XDG_RUNTIME_DIR="$work/run" OUT="$out" REPO="$repo"
mkdir -m 700 -p "$XDG_RUNTIME_DIR"
env "$@" QT_QPA_PLATFORM=offscreen timeout "${LIMIT:-240}" quickshell -p "$work" 2>&1 |
  grep -vE 'wl_display|hyprland|Hyprland|window masks|Configuration Loaded|paths|toplevel' || true
