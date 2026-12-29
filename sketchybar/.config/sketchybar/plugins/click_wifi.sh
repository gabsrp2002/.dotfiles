#!/usr/bin/env bash
# Thin IPC dispatcher for SketchyBar's persistent CoreWLAN Wi-Fi daemon.
# Auto-spawns wifi_daemon.swift if not running and forwards commands over a FIFO.

CONFIG_DIR="${CONFIG_DIR:-$HOME/.config/sketchybar}"
PLUGIN_DIR="$CONFIG_DIR/plugins"

DAEMON_SCRIPT="$PLUGIN_DIR/wifi_daemon.swift"
PID_FILE="/tmp/sketchybar_wifi_daemon.pid"
PIPE_FILE="/tmp/sketchybar_wifi_daemon.pipe"

ACTION="${1:-}"

# Handle mouse events from popup children (`hover` arg)
if [ "$ACTION" = "hover" ]; then
    case "${SENDER:-}" in
        mouse.entered)  ACTION="hover_enter" ;;
        mouse.exited)   ACTION="hover_exit" ;;
        mouse.scrolled) ACTION="scroll" ;;
        *) exit 0 ;;
    esac
fi

ensure_daemon() {
    local pid=""
    if [ -f "$PID_FILE" ]; then
        pid=$(cat "$PID_FILE" 2>/dev/null || true)
    fi
    if [ -p "$PIPE_FILE" ] && [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        return 0
    fi
    local sb_pid
    sb_pid=$(pgrep -x sketchybar 2>/dev/null | head -n1 || true)
    CONFIG_DIR="$CONFIG_DIR" swift "$DAEMON_SCRIPT" ${sb_pid:+--sketchybar-pid "$sb_pid"} >/dev/null 2>&1 &
    local i=0
    while [ "$i" -lt 20 ]; do
        [ -p "$PIPE_FILE" ] && return 0
        sleep 0.05
        i=$((i + 1))
    done
    return 1
}

send_cmd() {
    ensure_daemon || return 1
    printf '%s\n' "$1" > "$PIPE_FILE" 2>/dev/null
}

case "$ACTION" in
    show|hide|theme|refresh|toggle_power)
        send_cmd "$ACTION"
        ;;
    "")
        send_cmd "toggle_power"
        ;;
    hover_enter)
        send_cmd "hover_enter ${NAME:-wifi}"
        ;;
    hover_exit)
        send_cmd "hover_exit ${NAME:-wifi}"
        ;;
    scroll)
        send_cmd "scroll ${SCROLL_DELTA:-0}"
        ;;
    connect)
        TARGET_SSID="${2:-}"
        [ -z "$TARGET_SSID" ] && exit 0
        IS_SAVED="${3:-0}"
        IS_OPEN="${4:-0}"
        ROW_ITEM="${5:-}"
        B64_SSID=$(printf '%s' "$TARGET_SSID" | base64 | tr -d '\n')
        send_cmd "connect $B64_SSID $IS_SAVED $IS_OPEN $ROW_ITEM"
        ;;
    *)
        exit 0
        ;;
esac
