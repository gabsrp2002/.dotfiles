#!/bin/bash

case "$SENDER" in
  mouse.exited.global)
    sketchybar --set apple.logo popup.drawing=off
    ;;
  mouse.entered)
    source "${CONFIG_DIR:-$HOME/.config/sketchybar}/colors.sh"
    sketchybar --set "$NAME" background.color="$SURFACE_COLOR"
    ;;
  mouse.exited)
    sketchybar --set "$NAME" background.color=0x00000000
    ;;
esac
