#!/bin/bash
# NOTE: Invoked every 2s via update_freq=2 (plus mouse events). Relying on
# wifi_change or slower polling was tested previously and introduced a noticeable
# delay when Wi-Fi/VPN status changed, so keep this fast 2s poll.

case "$SENDER" in
    mouse.entered)
        exec "$CONFIG_DIR/plugins/click_wifi.sh" show
        ;;
    mouse.exited)
        exec "$CONFIG_DIR/plugins/click_wifi.sh" hover_exit
        ;;
    mouse.scrolled)
        exec "$CONFIG_DIR/plugins/click_wifi.sh" scroll
        ;;
    theme)
        "$CONFIG_DIR/plugins/click_wifi.sh" theme >/dev/null 2>&1 &
        ;;
esac

# Fast VPN check and WiFi summary extraction
IS_VPN=$(scutil --nc list 2>/dev/null | grep -q Connected && echo 1 || echo 0)
SSID=$(ipconfig getsummary en0 2>/dev/null | awk -F': ' '/  SSID : / {print $2; exit}')

STATE_FILE="/tmp/sketchybar_wifi_bar_state"
STATE="${IS_VPN}|${SSID}"
if [ "$SENDER" = "routine" ] && [ "$(cat "$STATE_FILE" 2>/dev/null)" = "$STATE" ]; then
    exit 0
fi
printf '%s' "$STATE" > "$STATE_FILE"

source "$CONFIG_DIR/colors.sh"

MAX_CHARS=20

LABEL="$SSID"

# Check if the string length exceeds the maximum
if [[ ${#LABEL} -gt $MAX_CHARS ]]; then
    LABEL="${LABEL:0:((MAX_CHARS - 3))}..."
fi

should_draw_label=true

# Set icon and color based on connection status
if [[ $IS_VPN -eq 1 ]] && [[ $SSID = *"iPhone"* ]]; then
    ICON_COLOR=$GREEN
    ICON=󰴳
elif [[ $IS_VPN -eq 1 ]] && [[ -n $SSID ]]; then
    ICON_COLOR=$GREEN
    ICON=󰤪
elif [[ $SSID = *"iPhone"* ]]; then
    ICON_COLOR=$ROSEWATER
    ICON=󰌹
elif [[ -n $SSID ]]; then
    ICON_COLOR=$MAUVE
    ICON=󰤨
else
    ICON_COLOR=$RED
    ICON=󰤮
    should_draw_label=false
fi

if $should_draw_label; then
    sketchybar --set "${NAME:-wifi}" \
        icon="$ICON" \
        icon.color="$ICON_COLOR" \
        icon.padding_right=4 \
        label.drawing="on" \
        label="$LABEL"
else
    sketchybar --set "${NAME:-wifi}" \
        icon="$ICON" \
        icon.color="$ICON_COLOR" \
        icon.padding_right=3 \
        label.drawing="off"
fi
