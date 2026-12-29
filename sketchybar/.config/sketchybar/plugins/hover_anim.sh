#!/usr/bin/env bash
# Shared smooth hover & popup animation helpers for SketchyBar.
# Usage:
#   hover_anim.sh enter <item>
#   hover_anim.sh exit <item>
#   hover_anim.sh popup_open <parent>

HOVER_CURVE="tanh"
HOVER_FRAMES=8
TRANSPARENT="0x00000000"

action="${1:-}"
target="${2:-}"
[ -z "$target" ] && exit 0

case "$action" in
    enter)
        source "${CONFIG_DIR:-$HOME/.config/sketchybar}/colors.sh"
        sketchybar --animate "$HOVER_CURVE" "$HOVER_FRAMES" --set "$target" background.color="${SURFACE_COLOR:-0xff313244}" >/dev/null 2>&1
        ;;
    exit)
        sketchybar --animate "$HOVER_CURVE" "$HOVER_FRAMES" --set "$target" background.color="$TRANSPARENT" >/dev/null 2>&1
        ;;
    popup_open)
        sketchybar --set "$target" popup.y_offset=0 popup.drawing=on \
                   --animate "$HOVER_CURVE" "$HOVER_FRAMES" --set "$target" popup.y_offset=5 >/dev/null 2>&1
        ;;
esac
