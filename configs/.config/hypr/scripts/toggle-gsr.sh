#!/bin/bash
# toggle-gsr.sh - starts / stops a recording of the monitor under the pointer (gpu-screen-recorder).
# The record binding runs it when the shell is not running (with the shell, its capture overlay records). Both use
# the same pid file, plus "<start ms>\t<file>" in monolith-gsr.info, so either one stops what the other started
# and the bar shows the time.
PIDFILE=${XDG_RUNTIME_DIR:-/tmp}/monolith-gsr.pid
INFOFILE=${XDG_RUNTIME_DIR:-/tmp}/monolith-gsr.info

# sets $pid when the pid file names a live recorder: one that died leaves its file behind, and the number may belong
# to any other program by then
recorder_alive() {
    pid=$(cat "$PIDFILE" 2>/dev/null)
    case $pid in "" | *[!0-9]*) return 1 ;; esac
    tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null | grep -q gpu-screen-recorder
}

if recorder_alive; then
    kill -INT "$pid"
    rm -f "$PIDFILE" "$INFOFILE"
    notify-send -a "GPU-Screen-Recorder" "Recording" "Stopping recording..."
else
    dir=$(xdg-user-dir VIDEOS 2>/dev/null)
    [ -n "$dir" ] && [ "$dir" != "$HOME" ] || dir="$HOME/Videos"
    mkdir -p "$dir"
    file="$dir/$(date +%Y-%m-%d_%H-%M-%S).mp4"
    cursor=$(hyprctl -j cursorpos)
    monitor=$(hyprctl -j monitors | jq -r --argjson c "$cursor" \
        '.[] | select($c.x >= .x and $c.x < (.x + .width) and $c.y >= .y and $c.y < (.y + .height)) | .name')

    if [ -z "$monitor" ]; then
        notify-send -u critical "Recording" "Could not identify the monitor"
        exit 1
    fi

    gpu-screen-recorder -w "$monitor" -f 60 -k hevc -q ultra -bm qp -a default_output -o "$file" &
    pid=$!
    echo "$pid" > "$PIDFILE"
    printf '%s\t%s\n' "$(date +%s%3N)" "$file" > "$INFOFILE"

    sleep 0.8
    if kill -0 "$pid" 2>/dev/null; then
        notify-send -a "GPU-Screen-Recorder" "Recording started" "$monitor · HEVC · 60 FPS · Ultra quality"
    else
        rm -f "$PIDFILE" "$INFOFILE"
        notify-send -u critical "Recording" "Failed to start recorder"
    fi
fi
