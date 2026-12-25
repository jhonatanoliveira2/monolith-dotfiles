#!/usr/bin/env bash
# smoke-shell.sh - starts the whole shell (bar, menus, overlays, Settings app, widgets) and then the lock screen
# (lock.qml) in a nested Hyprland and fails on any QML error in their logs. It is the only test that loads the
# windows: the headless harnesses of tests/test-shell.sh cannot (Quickshell's panels need a Wayland compositor with
# layer-shell).
#
# It must be started from a running Wayland session and OPENS A WINDOW on it (the nested compositor) for about
# 40 seconds. Everything else is isolated: throw-away HOME and XDG_RUNTIME_DIR, private session bus, no system
# bus (no NetworkManager / BlueZ / UPower), no PipeWire, no network (a failing `curl` shadows the real one) - the
# real shell, settings and devices are not touched.
# Usage: bash tests/smoke-shell.sh [--keep] [--nothing]
#   --keep      leaves the log folder and prints its path
#   --nothing   with the Nothing theme active (a nothing.json like the one the Nix module writes), which is the only
#               way to load its LED components outside NixOS
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$ROOT/configs/.config/quickshell"
KEEP=0 NOTHING=0
for a; do case $a in --keep) KEEP=1 ;; --nothing) NOTHING=1 ;; *) echo "usage: $0 [--keep] [--nothing]" >&2; exit 2 ;; esac; done
PASS=0 FAIL=0
ok() { PASS=$(( PASS + 1 )); printf '  ok    %s\n' "$1"; }
ko() { FAIL=$(( FAIL + 1 )); printf '  FAIL  %s\n' "$1"; }

for t in Hyprland hyprctl dbus-run-session; do command -v "$t" >/dev/null 2>&1 || { echo "skip: $t is needed"; exit 0; }; done
QS=$(command -v qs || command -v quickshell || true)
[[ -n $QS ]] || { echo "skip: quickshell is needed"; exit 0; }
[[ -n ${WAYLAND_DISPLAY:-} && -n ${XDG_RUNTIME_DIR:-} ]] || { echo "skip: no Wayland session to nest in"; exit 0; }

# short paths: Hyprland's sockets live under XDG_RUNTIME_DIR/hypr/<long signature>/ and a socket path is limited
# to 108 bytes
TMP="$(mktemp -d /tmp/mono.XXXXXX)"
HPID=""
cleanup() {
    [[ -n $HPID ]] && kill "$HPID" 2>/dev/null
    wait 2>/dev/null
    if (( KEEP )); then echo "logs: $TMP"; else rm -rf "$TMP"; fi
}
trap cleanup EXIT
mkdir -p "$TMP/run" "$TMP/home/.config"
chmod 700 "$TMP/run"
case $WAYLAND_DISPLAY in /*) PARENT=$WAYLAND_DISPLAY ;; *) PARENT="$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ;; esac
if (( NOTHING )); then
    mkdir -p "$TMP/home/.config/monolith"
    printf '{ "defaults": { "enabled": true, "monochrome": true, "edgeGlow": true, "ledShape": "circle", "ledSize": 6, "ledSpacing": 3, "wallpaperStyle": "original" }, "palette": {} }\n' \
        >"$TMP/home/.config/monolith/nothing.json"
fi
printf -- '-- empty configuration for the nested compositor of tests/smoke-shell.sh\n' >"$TMP/hyprland.lua"

# no network either: a `curl` that always fails comes first in PATH (weather, lyrics, covers, update check)
mkdir -p "$TMP/bin"
printf '#!/bin/sh\nexit 22\n' >"$TMP/bin/curl"
chmod +x "$TMP/bin/curl"
# the clipboard history runs on the test's fake cliphist (tests/fake-cliphist.py), never on the real one
ln -s "$ROOT/tests/fake-cliphist.py" "$TMP/bin/cliphist"
ENVV=(env -i PATH="$TMP/bin:$PATH" HOME="$TMP/home" XDG_RUNTIME_DIR="$TMP/run" LANG=C.UTF-8
    DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent FAKE_CLIPHIST_DB="$TMP/cliphist.json")

echo "== nested Hyprland"
"${ENVV[@]}" WAYLAND_DISPLAY="$PARENT" Hyprland -c "$TMP/hyprland.lua" >"$TMP/hyprland.log" 2>&1 &
HPID=$!
SIG=""
for _ in $(seq 50); do
    for d in "$TMP/run/hypr"/*/; do [[ -d $d ]] && SIG=$(basename "$d"); done
    [[ -n $SIG && -S $TMP/run/hypr/$SIG/.socket.sock ]] && break
    sleep 0.2
done
if [[ -z $SIG ]] || ! kill -0 "$HPID" 2>/dev/null; then
    ko "the nested compositor did not start (see $TMP/hyprland.log)"; KEEP=1; exit 1
fi
ok "compositor up"
NEST=""
for f in "$TMP/run"/wayland-*; do [[ -S $f ]] && { NEST=$(basename "$f"); break; }; done
INNER=("${ENVV[@]}" WAYLAND_DISPLAY="$NEST" HYPRLAND_INSTANCE_SIGNATURE="$SIG" XDG_CURRENT_DESKTOP=Hyprland)

echo "== shell"
# the clipboard watchers (as autostart.lua starts them): copies in the nested session reach the history
"${INNER[@]}" bash "$ROOT/configs/.config/hypr/scripts/clipboard.sh" watch >"$TMP/clipwatch.log" 2>&1 &
"${INNER[@]}" timeout 60 dbus-run-session -- "$QS" -p "$SHELL_DIR" >"$TMP/shell.log" 2>&1 &
QPID=$!
ipc() { "${INNER[@]}" timeout 5 "$QS" -p "$SHELL_DIR" ipc call "$@" >>"$TMP/ipc.log" 2>&1; }
for _ in $(seq 40); do ipc shell close && break; sleep 0.3; done
if ! kill -0 "$QPID" 2>/dev/null; then ko "the shell exited at start"; else ok "shell started and answers IPC"; fi

# every menu, both overlays, every Settings page, the widget editor and one widget of each kind
for m in audio media network bluetooth power brightness notifications calendar center stats settings session; do
    ipc shell toggle "$m"; sleep 0.7
done
ipc shell close; sleep 0.6
key() { "${INNER[@]}" hyprctl dispatch "hl.dsp.send_shortcut({ mods = \"\", key = \"$1\" })" >/dev/null 2>&1; }
menus_up() { "${INNER[@]}" hyprctl layers -j | grep -c '"namespace": "qs-menu"'; }
# closed and opened again before it faded out: the menu still has the keyboard (Escape closes it)
ipc shell toggle session; sleep 0.8; ipc shell toggle session; ipc shell toggle session; sleep 0.8
up=$(menus_up); key Escape; sleep 0.8
[[ $up == 1 && $(menus_up) == 0 ]] && ok "a menu opened again at once has the keyboard" || ko "a menu opened again at once has the keyboard (open: $up, after Escape: $(menus_up))"
ipc shell close
ipc shell launcher; sleep 0.8; ipc shell launcher
ipc shell wallpaper; sleep 0.8; ipc shell wallpaper
pages=$(grep -oE '\{ id: "[a-z]+", glyph' "$SHELL_DIR/settings/Registry.qml" | sed -E 's/.*"([a-z]+)".*/\1/' | sort -u)
for p in ${pages:-system}; do ipc shell settings "$p"; sleep 0.7; done
ipc shell close
for w in clock weather media system lyrics; do ipc widgets add "$w"; sleep 0.3; done
ipc widgets edit; sleep 0.8; ipc widgets edit
# every widget at its smallest and largest size (compact / expanded layouts), as a pill where it has one, in each
# style; then back to a normal size (widgets/model.js)
wl=$("${INNER[@]}" timeout 5 "$QS" -p "$SHELL_DIR" ipc call widgets list 2>/dev/null)
styles=(card outline none glass glass)
i=0
for uid in $(jq -r '.[].uid' <<<"${wl:-[]}" 2>/dev/null); do
    ipc widgets size "$uid" 100 60; sleep 0.3
    ipc widgets size "$uid" 2000 2000; sleep 0.3
    ipc widgets set "$uid" shape pill; ipc widgets set "$uid" style "${styles[i % 5]}"; sleep 0.3
    ipc widgets size "$uid" 320 128; sleep 0.2
    i=$(( i + 1 ))
done
wl=$("${INNER[@]}" timeout 5 "$QS" -p "$SHELL_DIR" ipc call widgets list 2>/dev/null)
[[ $(jq '[.[] | select(has("w") and has("h") and has("shape") and has("style") and (has("size") | not))] | length' <<<"${wl:-[]}" 2>/dev/null) -ge 5 ]] \
    && ok "widgets are placed with the free-size model and take sizes, shapes and styles" || ko "widgets: the free-size model (list: ${wl:0:200})"
for pos in left bottom right top; do ipc shell bar "$pos"; sleep 0.8; done
ipc screenshot notify /nonexistent.png; sleep 0.5
# the capture overlay (capture/): keys reach it through the compositor; every mode and the timer, then Enter
# captures the screen (the frozen frame, cropped by the shell), the card shows, and the editor opens on the file
ipc capture open region; sleep 1.2
for k in Tab Tab Tab Tab T T T; do key "$k"; sleep 0.25; done
key Escape; sleep 0.5
ipc capture open screen; sleep 1.2
key Return; sleep 2
# the default folder is ~/Pictures/Screenshots (sorted into a subfolder per app when that is on)
shot=$(find "$TMP/home/Pictures" -type f -name '*.png' 2>/dev/null | head -n 1)
[[ -n $shot ]] && [[ $(head -c 8 "$shot" | od -An -tx1 | tr -d ' \n') == 89504e470d0a1a0a ]] && ok "a screenshot is saved from the overlay (PNG)" || ko "no screenshot was saved by the overlay"
[[ -n $shot ]] && { ipc capture edit "$shot"; sleep 1; key Escape; sleep 0.5; }
# the clipboard history (clip/): two copies go through the watchers into the list; the overlay pins the older one
# and Shift+Enter copies it back (no paste)
if command -v wl-copy >/dev/null 2>&1; then
    n0=$("${INNER[@]}" timeout 5 "$QS" -p "$SHELL_DIR" ipc call clipboard count 2>/dev/null)   # the screenshot above is in it
    printf 'smoke one' | "${INNER[@]}" wl-copy; sleep 0.8
    printf 'smoke two' | "${INNER[@]}" wl-copy; sleep 1.2
    n=$("${INNER[@]}" timeout 5 "$QS" -p "$SHELL_DIR" ipc call clipboard count 2>/dev/null)
    [[ -n $n0 && $n == $(( n0 + 2 )) ]] && ok "copies reach the clipboard history (watchers, store, the list updated by the event)" || ko "copies reach the clipboard history (count: ${n0:-none} -> ${n:-none})"
    ipc clipboard toggle; sleep 1
    key Tab; key Tab; key Tab; key Tab; key Tab; sleep 0.3          # every filter, back to all
    key Down; sleep 0.4
    "${INNER[@]}" hyprctl dispatch 'hl.dsp.send_shortcut({ mods = "CTRL", key = "P" })' >/dev/null 2>&1; sleep 0.8
    "${INNER[@]}" hyprctl dispatch 'hl.dsp.send_shortcut({ mods = "SHIFT", key = "Return" })' >/dev/null 2>&1; sleep 1
    pins="$TMP/home/.local/share/monolith/clip-pins"
    [[ $(jq -r '.[0].preview' "$pins/index.json" 2>/dev/null) == "smoke one" ]] && cmp -s <(printf 'smoke one') "$pins/$(jq -r '.[0].key' "$pins/index.json")" \
        && ok "the overlay pins an entry (its copy kept apart)" || ko "the overlay did not pin the entry"
    [[ $("${INNER[@]}" timeout 5 wl-paste --no-newline 2>/dev/null) == "smoke one" ]] && ok "Shift+Enter copies the entry back" || ko "Shift+Enter did not copy the entry back"
else
    echo "  skip  clipboard history: wl-copy is needed"
fi
ipc shell welcome; sleep 0.8; ipc shell close
sleep 1
kill -0 "$QPID" 2>/dev/null && ok "still running after every menu, page, overlay, widget and bar position" || ko "the shell died during the tour"
kill "$QPID" 2>/dev/null; wait "$QPID" 2>/dev/null

sed -i 's/\x1b\[[0-9;]*m//g' "$TMP/shell.log"
errs=$(grep -E 'TypeError|ReferenceError|RangeError|SyntaxError|is not a type|is not defined|Unable to assign|Cannot assign|Cannot read property|Failed to load|Binding loop|unavailable' "$TMP/shell.log" | sed -E 's/^ *(WARN|ERROR)[^:]*: //' | sort | uniq -c | sort -rn)
if [[ -z $errs ]]; then ok "no QML error in the log ($(wc -l <"$TMP/shell.log") lines)"
else ko "QML errors in the log:"; printf '%s\n' "$errs" | head -n 40 | sed 's/^/        /'; KEEP=1; fi

# the lock screen (lock.qml, its own process): it must lock the nested session (ext-session-lock), say so through
# the marker hypr/scripts/lock.sh waits for, and log no QML error; then it is killed (the nested compositor goes
# with it, so being left locked does not matter)
echo "== lock screen (lock.qml)"
mkdir -p "$TMP/run/monolith-lock"
"${INNER[@]}" MONOLITH_SETTINGS_READONLY=1 MONOLITH_LOCK_PAM=login timeout 30 dbus-run-session -- "$QS" -p "$SHELL_DIR/lock.qml" >"$TMP/lock.log" 2>&1 &
LPID=$!
for _ in $(seq 50); do [[ -e $TMP/run/monolith-lock/secure ]] && break; sleep 0.2; done
[[ -e $TMP/run/monolith-lock/secure ]] && ok "the session is locked" || ko "the session was not locked (see $TMP/lock.log)"
sleep 3                     # the cards, the clock's blink and a few samples
kill -0 "$LPID" 2>/dev/null && ok "still running while locked" || ko "lock.qml exited while locked"
kill "$LPID" 2>/dev/null; wait "$LPID" 2>/dev/null
sed -i 's/\x1b\[[0-9;]*m//g' "$TMP/lock.log"
errs=$(grep -E 'TypeError|ReferenceError|RangeError|SyntaxError|is not a type|is not defined|Unable to assign|Cannot assign|Cannot read property|Failed to load|Binding loop|unavailable' "$TMP/lock.log" | sed -E 's/^ *(WARN|ERROR)[^:]*: //' | sort | uniq -c | sort -rn)
if [[ -z $errs ]]; then ok "no QML error in the lock screen's log"
else ko "QML errors in the lock screen's log:"; printf '%s\n' "$errs" | head -n 40 | sed 's/^/        /'; KEEP=1; fi

echo
printf 'passed: %s   failed: %s\n' "$PASS" "$FAIL"
(( FAIL == 0 ))
