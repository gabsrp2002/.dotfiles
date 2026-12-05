#!/bin/sh

# The $NAME variable is passed from sketchybar and holds the name of
# the item invoking this script:
# https://felixkratz.github.io/SketchyBar/config/events#events-and-scripting

LABEL="$(date '+%d/%m %H:%M')"
STATE_FILE="/tmp/sketchybar_clock_last"

if [ "$SENDER" != "forced" ] && [ "$(cat "$STATE_FILE" 2>/dev/null)" = "$LABEL" ]; then
  exit 0
fi

printf '%s' "$LABEL" > "$STATE_FILE"
sketchybar --set "$NAME" label="$LABEL"

