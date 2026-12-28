#!/bin/bash

THEME_COLORS_FILE="$HOME/.config/theme/sketchybar.sh"

if [ ! -f "$THEME_COLORS_FILE" ] && [ -x "$HOME/scripts/switch_theme" ]; then
  "$HOME/scripts/switch_theme" catppuccin --generate-only >/dev/null 2>&1 || true
fi

if [ -f "$THEME_COLORS_FILE" ]; then
  source "$THEME_COLORS_FILE"
fi
