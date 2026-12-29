#!/bin/bash

PLUGIN_DIR="${CONFIG_DIR:-$HOME/.config/sketchybar}/plugins"

case "$SENDER" in
  mouse.exited.global)
    sketchybar --set apple.logo popup.drawing=off
    ;;
  mouse.entered)
    "$PLUGIN_DIR/hover_anim.sh" enter "$NAME"
    ;;
  mouse.exited)
    "$PLUGIN_DIR/hover_anim.sh" exit "$NAME"
    ;;
esac
