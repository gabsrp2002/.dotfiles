#!/usr/bin/env bash
# Interactive Bluetooth popup for SketchyBar.
# - Hover (mouse.entered on bar item): show popup immediately, then populate
#   paired devices and auto-scan for nearby unpaired devices in the background.
# - Left-click on bar item: toggle Bluetooth power on/off.
# - Hover keepalive: generation counter + 0.35s delay across bar item and rows.

CONFIG_DIR="${CONFIG_DIR:-$HOME/.config/sketchybar}"
PLUGIN_DIR="$CONFIG_DIR/plugins"

PARENT="bluetooth"
ACTION="${1:-}"
POOL_SIZE=15
ROW_WIDTH=240

FLAG="/tmp/sketchybar_bt_hover"
COUNT_FILE="${FLAG}.count"
HOVERED_DIR="/tmp/sketchybar_bt_hovered"
OPEN_TRACKER="/tmp/sketchybar_rift_popup_open"
LOOP_PID_FILE="/tmp/sketchybar_bt_loop.pid"
INQUIRY_CACHE="/tmp/sketchybar_bt_inquiry.json"
INQUIRY_PID_FILE="/tmp/sketchybar_bt_inquiry.pid"
ROWS_CACHE="/tmp/sketchybar_bt_rows.tsv"
RENDER_SIG="/tmp/sketchybar_bt_render.sig"
OFFSET_FILE="/tmp/sketchybar_bt_offset"
RENDER_LOCK="/tmp/sketchybar_bt_render.lock"

touch_flag() {
    touch "$FLAG"
    local count
    count=$(cat "$COUNT_FILE" 2>/dev/null || echo 0)
    echo $((count + 1)) > "$COUNT_FILE"
}

stop_loops() {
    local pid
    for f in "$LOOP_PID_FILE" "$INQUIRY_PID_FILE"; do
        if [ -f "$f" ]; then
            pid=$(cat "$f" 2>/dev/null || true)
            if [ -n "$pid" ]; then
                pkill -P "$pid" 2>/dev/null || true
                kill "$pid" 2>/dev/null || true
            fi
            rm -f "$f"
        fi
    done
    pkill -f "blueutil --inquiry" 2>/dev/null || true
}

hide_popup() {
    if [ "$(cat "$OPEN_TRACKER" 2>/dev/null || true)" = "$PARENT" ]; then
        rm -f "$OPEN_TRACKER"
    fi
    rm -f "$OFFSET_FILE" "$RENDER_SIG"
    rm -rf "$HOVERED_DIR"
    local -a reset_args=(--set "$PARENT" popup.drawing=off --set "${PARENT}.settings" background.color=0x00000000)
    local i
    for i in $(seq 0 $((POOL_SIZE - 1))); do
        reset_args+=(--set "${PARENT}.pool.${i}" background.color=0x00000000)
    done
    sketchybar "${reset_args[@]}" >/dev/null 2>&1
    stop_loops
}

schedule_hide() {
    local seen
    seen=$(cat "$COUNT_FILE" 2>/dev/null || echo 0)
    (
        sleep 0.35
        if [ "$(cat "$COUNT_FILE" 2>/dev/null || echo 0)" = "$seen" ] && [ -z "$(ls -A "$HOVERED_DIR" 2>/dev/null)" ]; then
            hide_popup
        fi
    ) >/dev/null 2>&1 &
}

# Handle mouse events from popup children (`hover` arg) or delegated from bluetooth.sh
if [ "$ACTION" = "hover" ]; then
    case "${SENDER:-}" in
        mouse.entered)  ACTION="hover_enter" ;;
        mouse.exited)   ACTION="hover_exit" ;;
        mouse.scrolled) ACTION="scroll" ;;
        *) exit 0 ;;
    esac
fi

# Fast-path hover keepalive and hide without sourcing colors.sh
case "$ACTION" in
    hover_enter)
        mkdir -p "$HOVERED_DIR"
        local_name="${NAME:-$PARENT}"
        touch "$HOVERED_DIR/$local_name"
        if [[ "$local_name" == "${PARENT}.settings" || "$local_name" == "${PARENT}.pool."* ]]; then
            rm -f "$HOVERED_DIR/$PARENT"
            "$PLUGIN_DIR/hover_anim.sh" enter "$local_name" >/dev/null 2>&1 &
        fi
        touch_flag
        exit 0
        ;;
    hover_exit)
        local_name="${NAME:-$PARENT}"
        rm -f "$HOVERED_DIR/$local_name"
        if [[ "$local_name" == "${PARENT}.settings" || "$local_name" == "${PARENT}.pool."* ]]; then
            "$PLUGIN_DIR/hover_anim.sh" exit "$local_name" >/dev/null 2>&1 &
        fi
        if [ -z "$(ls -A "$HOVERED_DIR" 2>/dev/null)" ]; then
            schedule_hide
        fi
        exit 0
        ;;
    hide)
        hide_popup
        exit 0
        ;;
esac

source "$CONFIG_DIR/colors.sh"

case "$ACTION" in
    toggle_device)
        ADDR="$2"
        IS_PAIRED="${3:-1}"
        ROW_ITEM="${4:-}"
        [ -z "$ADDR" ] && exit 0
        if [ "$(blueutil --is-connected "$ADDR" 2>/dev/null)" = "1" ]; then
            [ -n "$ROW_ITEM" ] && sketchybar --set "$ROW_ITEM" icon.color="$YELLOW"
            blueutil --disconnect "$ADDR" >/dev/null 2>&1
        else
            [ -n "$ROW_ITEM" ] && sketchybar --set "$ROW_ITEM" icon.color="$YELLOW"
            if [ "$IS_PAIRED" = "0" ]; then
                blueutil --pair "$ADDR" >/dev/null 2>&1
            fi
            blueutil --connect "$ADDR" >/dev/null 2>&1
        fi
        "$0" render_once >/dev/null 2>&1
        exit 0
        ;;
esac

# Left-click on the bar item (no ACTION arg) or explicit toggle_power toggles Bluetooth power
if [ -z "$ACTION" ] || [ "$ACTION" = "toggle_power" ]; then
    hide_popup
    status=$(blueutil --power 2>/dev/null)
    if [ "$status" = "1" ]; then
        blueutil --power 0
        echo "0" > /tmp/sketchybar_bt_state
        sketchybar --set "$PARENT" icon="󰂲"
    else
        blueutil --power 1
        echo "1" > /tmp/sketchybar_bt_state
        sketchybar --set "$PARENT" icon=""
    fi
    exit 0
fi

build_device_rows() {
    local bt_power
    bt_power=$(blueutil --power 2>/dev/null || echo "0")
    if [ "$bt_power" != "1" ]; then
        printf 'OFF\n' > "${ROWS_CACHE}.tmp" && mv -f "${ROWS_CACHE}.tmp" "$ROWS_CACHE"
        return 0
    fi

    local paired_json inquiry_json merged_tsv
    paired_json=$(blueutil --paired --format json 2>/dev/null || echo "[]")
    inquiry_json="[]"
    [ -s "$INQUIRY_CACHE" ] && inquiry_json=$(cat "$INQUIRY_CACHE" 2>/dev/null || echo "[]")

    merged_tsv=$(jq -rn \
        --argjson paired "$paired_json" \
        --argjson inq "$inquiry_json" '
        ($paired | map(select(.name != null and .name != "")) | map({
            address: .address,
            name: .name,
            connected: (.connected // false),
            paired: true
        })) as $p
        | ($p | map(.address)) as $p_addrs
        | ($inq | map(select(.name != null and .name != "" and ((.address) as $a | ($p_addrs | index($a)) == null))) | map({
            address: .address,
            name: .name,
            connected: (.connected // false),
            paired: false
        })) as $u
        | ($p + $u)
        | sort_by((if .connected then 0 else 1 end), (if .paired then 0 else 1 end), .name)
        | .[]
        | [.address, .name, (if .connected then "1" else "0" end), (if .paired then "1" else "0" end)]
        | join("\u001f")
    ' 2>/dev/null)

    local sep=$'\x1f'
    local out_rows=""
    local addr name conn paired icon ic lc label
    while IFS=$'\x1f' read -r addr name conn paired; do
        [ -n "$addr" ] || continue
        if [ "$conn" = "1" ]; then
            icon="󰂱"
            ic="$GREEN"
            lc="$TEXT_COLOR"
            label="$name"
        elif [ "$paired" = "1" ]; then
            icon=""
            ic="$SUBTEXT_COLOR"
            lc="$SUBTEXT_COLOR"
            label="$name"
        else
            icon="󰂰"
            ic="$PEACH"
            lc="$SUBTEXT_COLOR"
            label="$name (New)"
        fi
        if [ "${#label}" -gt 26 ]; then
            label="${label:0:25}…"
        fi
        out_rows+="${icon}${sep}${ic}${sep}${label}${sep}${lc}${sep}${PLUGIN_DIR}/click_bluetooth.sh toggle_device '${addr}' '${paired}'"$'\n'
    done <<< "$merged_tsv"

    printf '%s' "$out_rows" > "${ROWS_CACHE}.tmp"
    mv -f "${ROWS_CACHE}.tmp" "$ROWS_CACHE"
}

render_viewport() {
    [ -f "$ROWS_CACHE" ] || build_device_rows

    local -a args=()
    local pool_i=0
    local total=0
    local offset=0
    local first_line=""
    IFS= read -r first_line < "$ROWS_CACHE" 2>/dev/null || true

    if [ "$first_line" = "OFF" ]; then
        args+=(--set "${PARENT}.pool.0"
            drawing=on
            width="$ROW_WIDTH"
            icon="󰂲"
            icon.color="$RED"
            label="Bluetooth is Off (click to turn on)"
            label.color="$TEXT_COLOR"
            click_script="$PLUGIN_DIR/click_bluetooth.sh toggle_power")
        pool_i=1
    else
        local -a rows_icon=() rows_ic=() rows_label=() rows_lc=() rows_cmd=()
        local icon ic label lc cmd
        while IFS=$'\x1f' read -r icon ic label lc cmd; do
            [ -n "$icon" ] || continue
            rows_icon+=("$icon")
            rows_ic+=("$ic")
            rows_label+=("$label")
            rows_lc+=("$lc")
            rows_cmd+=("$cmd")
        done < "$ROWS_CACHE"

        total="${#rows_label[@]}"
        offset=$(cat "$OFFSET_FILE" 2>/dev/null || echo 0)
        local max_offset=$((total - POOL_SIZE))
        [ "$max_offset" -lt 0 ] && max_offset=0
        [ "$offset" -gt "$max_offset" ] && offset="$max_offset"
        [ "$offset" -lt 0 ] && offset=0
        echo "$offset" > "$OFFSET_FILE"

        local idx="$offset"
        local child
        while [ "$idx" -lt "$total" ] && [ "$pool_i" -lt "$POOL_SIZE" ]; do
            child="${PARENT}.pool.${pool_i}"
            args+=(--set "$child"
                drawing=on
                width="$ROW_WIDTH"
                icon="${rows_icon[$idx]}"
                icon.color="${rows_ic[$idx]}"
                label="${rows_label[$idx]}"
                label.color="${rows_lc[$idx]}"
                click_script="${rows_cmd[$idx]} '$child'")
            pool_i=$((pool_i + 1))
            idx=$((idx + 1))
        done

        # If inquiry is actively running and we still have room, show a subtle scanning row
        if [ -f "$INQUIRY_PID_FILE" ] && kill -0 "$(cat "$INQUIRY_PID_FILE" 2>/dev/null)" 2>/dev/null && [ "$pool_i" -lt "$POOL_SIZE" ]; then
            child="${PARENT}.pool.${pool_i}"
            args+=(--set "$child"
                drawing=on
                width="$ROW_WIDTH"
                icon="󰑐"
                icon.color="$SAPPHIRE"
                label="Scanning nearby devices…"
                label.color="$SUBTEXT_COLOR"
                click_script="")
            pool_i=$((pool_i + 1))
        fi
    fi

    if [ "$total" -gt "$POOL_SIZE" ]; then
        local start_n=$((offset + 1))
        local end_n=$((offset + pool_i))
        [ "$end_n" -gt "$total" ] && end_n="$total"
        args+=(--set "${PARENT}.settings" label="Bluetooth Settings… (${start_n}–${end_n}/${total} ↕)")
    else
        args+=(--set "${PARENT}.settings" label="Open Bluetooth Settings…")
    fi

    while [ "$pool_i" -lt "$POOL_SIZE" ]; do
        args+=(--set "${PARENT}.pool.${pool_i}" drawing=off)
        pool_i=$((pool_i + 1))
    done

    if [ "${#args[@]}" -gt 0 ]; then
        local sig="${args[*]}"
        if [ "$(cat "$RENDER_SIG" 2>/dev/null || true)" != "$sig" ]; then
            printf '%s' "$sig" > "$RENDER_SIG"
            sketchybar "${args[@]}" >/dev/null 2>&1
        fi
    fi
}

render_devices() {
    if ! mkdir "$RENDER_LOCK" 2>/dev/null; then
        if [ $(($(date +%s) - $(stat -f %m "$RENDER_LOCK" 2>/dev/null || echo 0))) -gt 5 ]; then
            rm -rf "$RENDER_LOCK"
            mkdir "$RENDER_LOCK" 2>/dev/null || return 0
        else
            return 0
        fi
    fi
    trap 'rmdir "$RENDER_LOCK" 2>/dev/null || true' RETURN
    build_device_rows
    render_viewport
}

if [ "$ACTION" = "scroll" ]; then
    touch_flag
    [ "$(cat "$OPEN_TRACKER" 2>/dev/null || true)" = "$PARENT" ] || exit 0
    delta="${SCROLL_DELTA:-0}"
    [ "$delta" -eq 0 ] 2>/dev/null && exit 0
    offset=$(cat "$OFFSET_FILE" 2>/dev/null || echo 0)
    if [ "$delta" -lt 0 ] 2>/dev/null; then
        step=$(( -delta > 3 ? 3 : (-delta < 1 ? 1 : -delta) ))
        offset=$((offset + step))
    elif [ "$delta" -gt 0 ] 2>/dev/null; then
        step=$(( delta > 3 ? 3 : (delta < 1 ? 1 : delta) ))
        offset=$((offset - step))
        [ "$offset" -lt 0 ] && offset=0
    fi
    echo "$offset" > "$OFFSET_FILE"
    render_viewport
    exit 0
fi

if [ "$ACTION" = "render_once" ]; then
    render_devices
    exit 0
fi

# Hover on bar item (`show`): keep alive if already open, otherwise open popup
mkdir -p "$HOVERED_DIR" && rm -f "$HOVERED_DIR"/* && touch "$HOVERED_DIR/$PARENT"
touch_flag
PREVIOUS_OPEN=$(cat "$OPEN_TRACKER" 2>/dev/null || true)
if [ "$PREVIOUS_OPEN" = "$PARENT" ]; then
    exit 0
fi

echo 0 > "$OFFSET_FILE"
rm -f "$RENDER_SIG"

# Close any other open popup (wifi or rift workspace popup) and open ours IMMEDIATELY
if [ -n "$PREVIOUS_OPEN" ] && [ "$PREVIOUS_OPEN" != "$PARENT" ] && [ "$PREVIOUS_OPEN" != "wifi" ]; then
    sketchybar --set "$PREVIOUS_OPEN" popup.drawing=off --set wifi popup.drawing=off --set "$PARENT" popup.y_offset=0 popup.drawing=on --animate tanh 8 --set "$PARENT" popup.y_offset=5 >/dev/null 2>&1
else
    sketchybar --set wifi popup.drawing=off --set "$PARENT" popup.y_offset=0 popup.drawing=on --animate tanh 8 --set "$PARENT" popup.y_offset=5 >/dev/null 2>&1
fi
printf '%s' "$PARENT" > "$OPEN_TRACKER"

stop_loops
# Also stop any lingering wifi background loops if wifi was open
if [ "$PREVIOUS_OPEN" = "wifi" ]; then
    "$PLUGIN_DIR/click_wifi.sh" hide >/dev/null 2>&1 &
fi

# Populate devices and start background inquiry asynchronously
(
    sh -c 'echo $PPID' > "$INQUIRY_PID_FILE"
    render_devices
    while [ "$(cat "$OPEN_TRACKER" 2>/dev/null || true)" = "$PARENT" ]; do
        out=$(blueutil --inquiry 4 --format json 2>/dev/null)
        [ "$(cat "$OPEN_TRACKER" 2>/dev/null || true)" = "$PARENT" ] || break
        if [ -n "$out" ]; then
            printf '%s' "$out" > "${INQUIRY_CACHE}.tmp" && mv "${INQUIRY_CACHE}.tmp" "$INQUIRY_CACHE"
            "$0" render_once
        fi
        sleep 1
    done
    rm -f "$INQUIRY_PID_FILE"
) >/dev/null 2>&1 &

# Auto-update loop while popup stays open
(
    sh -c 'echo $PPID' > "$LOOP_PID_FILE"
    while [ "$(cat "$OPEN_TRACKER" 2>/dev/null || true)" = "$PARENT" ]; do
        sleep 2
        [ "$(cat "$OPEN_TRACKER" 2>/dev/null || true)" = "$PARENT" ] || break
        "$0" render_once
    done
    rm -f "$LOOP_PID_FILE"
) >/dev/null 2>&1 &
