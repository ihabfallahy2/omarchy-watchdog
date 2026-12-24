#!/bin/bash
# Makes every picture in the README. Needs Omarchy, ffmpeg, ImageMagick and node; CHROME can name a Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
themes=${OMARCHY_PATH:-/usr/share/omarchy}/themes
home() {                     # a home folder with nothing in it but a theme
  mkdir -p "$work/$1/.local/state/omarchy/current/theme"
  cp "$themes/$1/colors.toml" "$work/$1/.local/state/omarchy/current/theme/"
  echo "$work/$1"
}
film() {
  LIMIT=900 tools/render.sh tools/record.qml "$work/$1" HOME="$(home tokyo-night)" SCENE="$1" QT_SCALE_FACTOR=2
  ffmpeg -v error -y -framerate 14 -i "$work/$1/f%04d.png" \
    -vf "split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" "docs/$1.gif"
}
case ${1:-all} in
  story | banner) film "$1" ;;
  all) film story; film banner ;;&
  all | stills)
    still() { tools/render.sh tools/pages.qml "$work/$1" HOME="$(home "$1")" SCENE="$2" QT_SCALE_FACTOR="${3:-2}"; }
    still tokyo-night views; cp "$work/tokyo-night/views.png" docs/views.png
    still tokyo-night pages; cp "$work/tokyo-night/pages.png" docs/pages.png
    for t in gruvbox rose-pine everforest catppuccin-latte; do still $t theme 1.5; done
    magick "$work"/{gruvbox,rose-pine,everforest,catppuccin-latte}/theme.png +append docs/themes.png
    node tools/demo_dashboard.mjs 47899 cube & server=$!
    sleep 1; node tools/shoot.mjs http://127.0.0.1:47899/ docs/dashboard.png 4500 1280 1010 1.5; kill $server
    magick docs/views.png -resize 1600x preview.png ;;
esac
