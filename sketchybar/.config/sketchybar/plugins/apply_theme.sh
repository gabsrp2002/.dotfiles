#!/bin/bash

set -euo pipefail

export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
CONFIG_DIR="${CONFIG_DIR:-$HOME/.config/sketchybar}"
source "$CONFIG_DIR/colors.sh"

ACTIVE_THEME="catppuccin"
if [ -f "$HOME/.config/theme/current" ]; then
  ACTIVE_THEME="$(tr -d '[:space:]' < "$HOME/.config/theme/current")"
fi

args=(
  --bar color="$BAR_COLOR"
  --default icon.color="$TEXT_COLOR" label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR"
  --set apple.logo icon.color="$ROSEWATER" background.color="$BASE_COLOR" popup.background.border_color="$BORDER_COLOR" popup.background.color="$BASE_COLOR"
  --set disk icon.color="$GREEN" label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR"
  --set front_app icon.color="$TEXT_COLOR" label.color="$SUBTEXT_COLOR" background.color="$OVERLAY_COLOR"
  --set rift_mode label.color="$BASE_COLOR"
  --set cpu icon.color="$TEAL" label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR"
  --set ram icon.color="$RED" label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR"
  --set clock icon.color="$PEACH" label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR"
  --set volume icon.color="$SAPPHIRE" label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR"
  --set battery label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR"
  --set bluetooth icon.color="$BLUE" label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR" popup.background.border_color="$BORDER_COLOR" popup.background.color="$BASE_COLOR"
  --set bluetooth.settings icon.color="$LAVENDER" label.color="$SUBTEXT_COLOR"
  --set wifi label.color="$SUBTEXT_COLOR" background.color="$SURFACE_COLOR" popup.background.border_color="$BORDER_COLOR" popup.background.color="$BASE_COLOR"
  --set wifi.settings icon.color="$LAVENDER" label.color="$SUBTEXT_COLOR"
)

PALETTE_DIR="$HOME/.local/share/themes/palettes"
if [ -d "$PALETTE_DIR" ]; then
  for palette_file in "$PALETTE_DIR"/*.json; do
    [ -f "$palette_file" ] || continue
    p_name="$(basename "$palette_file" .json)"
    p_label="$(jq -r '.label // .name' "$palette_file")"
    p_icon_color_key="$(jq -r '.icon_color // "blue"' "$palette_file")"
    p_icon_var="$(echo "$p_icon_color_key" | tr '[:lower:]' '[:upper:]')"
    p_icon_color="${!p_icon_var:-$BLUE}"
    if [ "$ACTIVE_THEME" = "$p_name" ]; then
      p_display="✓ ${p_label}"
      p_label_color="$TEXT_COLOR"
    else
      p_display="${p_label}"
      p_label_color="$SUBTEXT_COLOR"
    fi
    args+=(
      --set "apple.theme.${p_name}"
      icon.color="$p_icon_color"
      label="$p_display"
      label.color="$p_label_color"
      background.color="$TRANSPARENT"
    )
  done
fi

sketchybar --animate tanh 12 "${args[@]}"

# Clear stale color caches so dynamic items repaint with the new palette
rm -rf /tmp/sketchybar_rift_state /tmp/sketchybar_wifi_bar_state /tmp/sketchybar_bt_render.sig /tmp/sketchybar_wifi_render.sig

sketchybar --trigger rift_workspace_changed --trigger rift_mode_change
NAME=battery CONFIG_DIR="$CONFIG_DIR" "$CONFIG_DIR/plugins/battery.sh" &
NAME=wifi SENDER=theme CONFIG_DIR="$CONFIG_DIR" "$CONFIG_DIR/plugins/wifi.sh" &
wait
