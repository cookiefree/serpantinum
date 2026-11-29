#!/usr/bin/env bash
# Keyboard backlight control. The kernel sends no event when these LEDs are
# written, so changes made here are announced to the shell over IPC.

SCRIPT_DIR="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
LEDS_DIR="/sys/class/leds"

usage() {
    echo "Usage: kbd-backlight [get | set <0-100> | raise [percent] | lower [percent]] [--quiet]" >&2
    exit 1
}

find_device() {
    local dir
    for dir in "$LEDS_DIR"/*kbd_backlight*; do
        if [ -r "$dir/brightness" ] && [ -r "$dir/max_brightness" ]; then
            basename "$dir"
            return 0
        fi
    done
    return 1
}

is_percent() {
    [[ "$1" =~ ^[0-9]{1,3}$ ]] && [ "$((10#$1))" -le 100 ]
}

QUIET=false
ARGS=()
for arg in "$@"; do
    case "$arg" in
        --quiet) QUIET=true ;;
        --verbose) ;;
        *) ARGS+=("$arg") ;;
    esac
done
ACTION="${ARGS[0]:-get}"
VALUE="${ARGS[1]:-}"

if ! DEVICE="$(find_device)"; then
    [ "$ACTION" = get ] && echo "-1"
    exit 1
fi

CURRENT="$(<"$LEDS_DIR/$DEVICE/brightness")"
MAX="$(<"$LEDS_DIR/$DEVICE/max_brightness")"
[ "$MAX" -gt 0 ] || exit 1

to_percent() { echo $(( ($1 * 100 + MAX / 2) / MAX )); }
to_raw() { echo $(( ($1 * MAX + 50) / 100 )); }

case "$ACTION" in
    get)
        to_percent "$CURRENT"
        exit 0
        ;;
    set)
        is_percent "$VALUE" || usage
        NEW="$(to_raw "$((10#$VALUE))")"
        ;;
    raise|lower)
        VALUE="${VALUE:-5}"
        is_percent "$VALUE" || usage
        SIGN=1
        [ "$ACTION" = lower ] && SIGN=-1
        # Step in percent so repeated presses do not accumulate rounding errors.
        NEW="$(to_raw $(( $(to_percent "$CURRENT") + SIGN * 10#$VALUE )))"
        # Keyboards with only a few levels still move by one per press.
        [ $(( (NEW - CURRENT) * SIGN )) -gt 0 ] || NEW=$((CURRENT + SIGN))
        ;;
    *)
        usage
        ;;
esac

[ "$NEW" -gt "$MAX" ] && NEW="$MAX"
[ "$NEW" -lt 0 ] && NEW=0

if [ -w "$LEDS_DIR/$DEVICE/brightness" ]; then
    echo "$NEW" > "$LEDS_DIR/$DEVICE/brightness" || exit 1
else
    # logind lets the active session set LEDs without root.
    busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
        org.freedesktop.login1.Session SetBrightness ssu leds "$DEVICE" "$NEW" || exit 1
fi

if [ "$QUIET" = false ]; then
    SHELL_QML="${SERPANTINUM_DIR:-"$(dirname "$SCRIPT_DIR")"}/quickshell/Shell.qml"
    quickshell -p "$SHELL_QML" ipc call osd keyboardBacklight "$(to_percent "$NEW")" >/dev/null 2>&1
fi
exit 0
