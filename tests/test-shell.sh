#!/usr/bin/env bash
# test-shell.sh - tests of the Quickshell code that can run without a compositor: singletons are loaded by small
# harnesses (tests/qml/*.qml) on Qt's "offscreen" platform, in a throw-away HOME / XDG_RUNTIME_DIR with a private
# session bus and no system bus, so nothing of the real session (settings, notifications, Bluetooth) is touched.
# Needs quickshell (qs) and dbus-run-session; without them the tests are skipped (exit 0).
# Usage: bash tests/test-shell.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$ROOT/configs/.config/quickshell"
PASS=0 FAIL=0
ok() { PASS=$(( PASS + 1 )); printf '  ok    %s\n' "$1"; }
ko() { FAIL=$(( FAIL + 1 )); printf '  FAIL  %s\n' "$1"; }
check() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else ko "$d"; fi; }

QS=$(command -v qs || command -v quickshell || true)
if [[ -z $QS ]] || ! command -v dbus-run-session >/dev/null 2>&1; then
    echo "skip: quickshell and dbus-run-session are needed"
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# run_harness <name> [VAR=value...]: runs tests/qml/<name>.qml next to links to the shell's folders in a fresh
# environment; the log goes to $LOG, the state dir is $STATE
run_harness() {
    local name=$1
    shift
    local h="$TMP/$name-$RANDOM"
    mkdir -p "$h/shell" "$h/run"
    chmod 700 "$h/run"
    cp "$ROOT/tests/qml/$name.qml" "$h/shell/shell.qml"
    local d
    for d in core services components scripts; do ln -s "$SHELL_DIR/$d" "$h/shell/$d"; done
    LOG="$h/log"
    env -i PATH="$PATH" HOME="${HOME_DIR:-$h/home}" XDG_RUNTIME_DIR="$h/run" LANG=C.UTF-8 QT_QPA_PLATFORM=offscreen \
        DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent "$@" \
        timeout 20 dbus-run-session -- "$QS" -p "$h/shell" >"$LOG" 2>&1
    sed -i 's/\x1b\[[0-9;]*m//g' "$LOG"
}
result() { sed -n "s/^.*RESULT $1=//p" "$LOG" | tail -n 1; }
no_qml_errors() { ! grep -E 'TypeError|ReferenceError|is not a type|Failed to load configuration|Unable to assign|Cannot assign' "$LOG"; }

new_home() { HOME_DIR="$TMP/home-$RANDOM"; STATE="$HOME_DIR/.local/state/quickshell-monolith"; mkdir -p "$STATE"; }

echo "== settings.json"
new_home
run_harness settings
check "no file: loads without QML errors" no_qml_errors
check "no file: settings.json is created" test -s "$STATE/settings.json"
check "no file: what was created is a JSON object" jq -e 'type == "object"' "$STATE/settings.json"
[[ $(result corrupted) == false ]] && ok "no file: not reported as unusable" || ko "no file: not reported as unusable"

new_home
printf '{ "dnd": true, "volumeStep": 7, "unknownKey": 1 }\n' >"$STATE/settings.json"
run_harness settings
[[ $(result dnd) == true && $(result volumeStep) == 7 ]] && ok "valid file: values are read" || ko "valid file: values are read"
[[ $(result corrupted) == false && -z $(find "$STATE" -name 'settings.json.bad-*') ]] && ok "valid file: no copy is made" || ko "valid file: no copy is made"

new_home
printf '{ "dnd": true, "volumeStep": 7,\n' >"$STATE/settings.json"      # cut in the middle
cp "$STATE/settings.json" "$TMP/broken"
run_harness settings MONOLITH_TEST_CHANGE=1
check "broken file: loads without QML errors" no_qml_errors
bad=$(find "$STATE" -name 'settings.json.bad-*' | head -n 1)
[[ -n $bad ]] && cmp -s "$bad" "$TMP/broken" && ok "broken file: an identical copy is kept (settings.json.bad-*)" || ko "broken file: an identical copy is kept (settings.json.bad-*)"
[[ $(result corrupted) == true && $(result backup) == "$bad" ]] && ok "broken file: the shell is told where the copy is" || ko "broken file: the shell is told where the copy is"
check "broken file: after the copy, a change is saved as valid JSON" jq -e '.dnd == true' "$STATE/settings.json"

new_home
printf '[1, 2, 3]\n' >"$STATE/settings.json"
run_harness settings
[[ -n $(find "$STATE" -name 'settings.json.bad-*') ]] && ok "not an object: copied aside as well" || ko "not an object: copied aside as well"

new_home
: >"$STATE/settings.json"
run_harness settings
[[ -z $(find "$STATE" -name 'settings.json.bad-*') ]] && jq -e 'type == "object"' "$STATE/settings.json" >/dev/null 2>&1 &&
    ok "empty file: replaced by the defaults, no copy" || ko "empty file: replaced by the defaults, no copy"

new_home
printf '{ "dnd": true,\n' >"$STATE/settings.json"
chmod 500 "$STATE"                                                        # the copy cannot be created
run_harness settings MONOLITH_TEST_CHANGE=1
chmod 700 "$STATE"
[[ $(cat "$STATE/settings.json") == '{ "dnd": true,' && $(result writeBlocked) == true ]] &&
    ok "broken file, copy impossible: the file is left untouched" || ko "broken file, copy impossible: the file is left untouched"

echo "== singletons (core/ and services/)"
new_home
run_harness services
check "every singleton loads without QML errors" no_qml_errors
n=$(( $(grep -c "^singleton " "$SHELL_DIR/core/qmldir") + $(grep -c "^singleton " "$SHELL_DIR/services/qmldir") ))
[[ $(result singletons) == "$n/$n" ]] && ok "all $n singletons are instantiated" || ko "all $n singletons are instantiated ($(result singletons))"

echo "== Nothing theme is optional (same configs/ on Arch and NixOS)"
[[ $(result nothing) == "false/false bar=top/capsule lookDone=false colours=dynamic" ]] && ok "without nothing.json: theme unavailable, the standard bar (top, capsule) and the dynamic palette" || ko "without nothing.json: theme unavailable, the standard bar (top, capsule) and the dynamic palette [$(result nothing)]"
new_home
mkdir -p "$HOME_DIR/.config/monolith"
printf '{ "defaults": { "enabled": true }, "palette": {} }\n' >"$HOME_DIR/.config/monolith/nothing.json"
run_harness services
check "with nothing.json: loads without QML errors" no_qml_errors
[[ $(result nothing) == "true/true bar=left/frame lookDone=true colours=default" ]] && ok "with nothing.json: theme active, its bar look and the original colours applied" || ko "with nothing.json: theme active, its bar look and the original colours applied [$(result nothing)]"
jq '.barPosition = "bottom" | .themeMode = "dynamic"' "$STATE/settings.json" >"$TMP/s.json" && cp "$TMP/s.json" "$STATE/settings.json"
run_harness services
[[ $(result nothing) == "true/true bar=bottom/frame lookDone=true colours=dynamic" ]] && ok "the look is applied once: a later choice in Settings stays" || ko "the look is applied once: a later choice in Settings stays [$(result nothing)]"
printf '{ "defaults": { "enabled": false } }\n' >"$HOME_DIR/.config/monolith/nothing.json"
run_harness services
[[ $(result nothing) == true/false* ]] && ok "theme present but disabled: not active" || ko "theme present but disabled: not active [$(result nothing)]"
[[ $(result wallpaperAtStart) == 0 ]] && ok "reading nothing.json at startup does not re-apply the wallpaper" || ko "reading nothing.json at startup does not re-apply the wallpaper [$(result wallpaperAtStart)]"
new_home
run_harness services MONOLITH_TEST=nothingfile
check "nothing.json written while running: no QML errors" no_qml_errors
[[ $(result nothingfile) == true/1 ]] && ok "nothing.json written while running (nothing-theme.sh on): the wallpaper is shown again, once" || ko "nothing.json written while running: the wallpaper is shown again, once [$(result nothingfile)]"
new_home
mkdir -p "$HOME_DIR/.config/monolith"
printf '{ "defaults": { "enabled": true } }\n' >"$HOME_DIR/.config/monolith/nothing.json"
run_harness services MONOLITH_TEST=nothingoff
[[ $(result nothingfile) == false/1 ]] && ok "nothing.json removed while running (nothing-theme.sh off): theme gone, the wallpaper shown again" || ko "nothing.json removed while running: theme gone, the wallpaper shown again [$(result nothingfile)]"

echo "== default wallpaper of each theme (services/Wallpapers.qml)"
# a fake wallpaper-menu in the test home: records what --set applies and writes the state file as the real one does
walls_home() { # walls_home [nothing]: both shipped wallpapers, the fake script, the Nothing theme when asked
    new_home
    mkdir -p "$HOME_DIR/Pictures/Wallpapers" "$HOME_DIR/.local/bin"
    : >"$HOME_DIR/Pictures/Wallpapers/blue_sky.png"; : >"$HOME_DIR/Pictures/Wallpapers/orange_horizon_snowy_ridge.jpg"
    cat >"$HOME_DIR/.local/bin/wallpaper-menu" <<'SH'
#!/bin/sh
[ "$1" = --set ] || exit 0
echo "${3##*/} $4" >>"$HOME/wm.log"
mkdir -p "$HOME/.local/state/wallpaper-menu" && printf '%s\t%s\t%s\n' "$2" "$4" "$3" >"$HOME/.local/state/wallpaper-menu/last"
SH
    chmod +x "$HOME_DIR/.local/bin/wallpaper-menu"
    if [[ ${1-} == nothing ]]; then
        mkdir -p "$HOME_DIR/.config/monolith"
        printf '{ "defaults": { "enabled": true } }\n' >"$HOME_DIR/.config/monolith/nothing.json"
    fi
}
applied() { tr '\n' ';' <"$HOME_DIR/wm.log" 2>/dev/null; }
walls_home
run_harness services
[[ $(applied) == "blue_sky.png ALL;" ]] && ok "first login, default theme: blue_sky.png" || ko "first login, default theme: blue_sky.png [$(applied)]"
walls_home nothing
run_harness services
[[ $(applied) == "orange_horizon_snowy_ridge.jpg ALL;" ]] && ok "first login, Nothing theme: its own default wallpaper" || ko "first login, Nothing theme: its own default wallpaper [$(applied)]"
walls_home
printf '{ "wpDefaultDone": true }\n' >"$STATE/settings.json"
mkdir -p "$HOME_DIR/.local/state/wallpaper-menu"
printf 'static\tDP-1\t%s\n' "$HOME_DIR/Pictures/Wallpapers/blue_sky.png" >"$HOME_DIR/.local/state/wallpaper-menu/last"
run_harness services MONOLITH_TEST=nothingfile
[[ $(applied) == "orange_horizon_snowy_ridge.jpg DP-1;"* ]] && ok "Nothing theme turned on: the default theme's wallpaper becomes the Nothing one" || ko "Nothing theme turned on: the default theme's wallpaper becomes the Nothing one [$(applied)]"
walls_home
printf '{ "wpDefaultDone": true }\n' >"$STATE/settings.json"
mkdir -p "$HOME_DIR/.local/state/wallpaper-menu"
: >"$HOME_DIR/Pictures/Wallpapers/mine.png"
printf 'static\tALL\t%s\n' "$HOME_DIR/Pictures/Wallpapers/mine.png" >"$HOME_DIR/.local/state/wallpaper-menu/last"
run_harness services MONOLITH_TEST=nothingfile
[[ $(applied) != *orange* ]] && ok "Nothing theme turned on: a wallpaper you chose stays" || ko "Nothing theme turned on: a wallpaper you chose stays [$(applied)]"

echo "== YouTube Music token"
if command -v python3 >/dev/null 2>&1 && command -v curl >/dev/null 2>&1; then
    # a local server that records the Authorization header of every request
    python3 - "$TMP/ytm.port" "$TMP/ytm.auth" <<'PY' &
import http.server, sys
class H(http.server.BaseHTTPRequestHandler):
    def reply(self):
        open(sys.argv[2], "a").write((self.headers.get("Authorization") or "-") + "\n")
        self.send_response(200); self.end_headers(); self.wfile.write(b"{}")
    do_GET = do_POST = reply
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(sys.argv[1], "w").write(str(s.server_address[1]))
s.serve_forever()
PY
    srv=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s $TMP/ytm.port ]] && break; sleep 0.2; done
    new_home
    run_harness services MONOLITH_TEST=ytm MONOLITH_TEST_PORT="$(cat "$TMP/ytm.port")"
    kill "$srv" 2>/dev/null
    [[ $(grep -c '^Bearer s3cret-token$' "$TMP/ytm.auth" 2>/dev/null) == 3 ]] && ok "the token reaches the API (action + two state reads)" || ko "the token reaches the API (action + two state reads)"
    # it must not be built into the command line
    ! grep -nE 'push\(.*ytmToken|"Authorization: Bearer " \+' "$SHELL_DIR/services/Media.qml" >/dev/null && ok "the token is not part of a command line" || ko "the token is not part of a command line"
else
    echo "  skip  python3 / curl not installed"
fi

echo "== VS Code colours"
new_home
mkdir -p "$HOME_DIR/.config/Code/User" "$HOME_DIR/.config/VSCodium/User" "$HOME_DIR/real"
printf '{\n  "editor.fontSize": 14\n}\n' >"$HOME_DIR/real/settings.json"
ln -s "$HOME_DIR/real/settings.json" "$HOME_DIR/.config/Code/User/settings.json"       # dotfiles managed by links
printf '{\n  // a comment\n  "editor.fontSize": 14,\n}\n' >"$HOME_DIR/.config/VSCodium/User/settings.json"
cp "$HOME_DIR/.config/VSCodium/User/settings.json" "$TMP/jsonc"
run_harness services MONOLITH_TEST=vscode
check "plain JSON: colours are added, other keys kept" jq -e '."editor.fontSize" == 14 and (."workbench.colorCustomizations" | type == "object")' "$HOME_DIR/real/settings.json"
check "a symlinked settings.json stays a link" test -L "$HOME_DIR/.config/Code/User/settings.json"
[[ -z $(find "$HOME_DIR" -name '*.monolith-tmp') ]] && ok "no temporary file is left" || ko "no temporary file is left"
check "JSON with comments: left untouched" cmp -s "$HOME_DIR/.config/VSCodium/User/settings.json" "$TMP/jsonc"
check "JSON with comments: the reason is logged" grep -q 'VS Code colours not written' "$LOG"

echo "== notifications"
if command -v gdbus >/dev/null 2>&1; then
    new_home
    run_harness services MONOLITH_TEST=notifs
    check "25 notifications: no QML errors" no_qml_errors
    is_r() { [[ $(result "$2") == "$3" ]] && ok "$1" || ko "$1 [$(result "$2")]"; }
    is_r "all of them were delivered to the shell's own server" sent true
    is_r "history capped at the limit, no toast and no timing entry left after they expire" notifs "history:10 popups:0 expiry:0 held:0"
else
    echo "  skip  gdbus not installed"
fi

echo "== Bluetooth pairing agent (bluetoothctl prompts)"
new_home
run_harness services MONOLITH_TEST=bt
check "prompts are parsed without QML errors" no_qml_errors
[[ $(result bt) == ok,ok,ok,ok,ok,ok,ok,ok,ok,ok,ok ]] && ok "confirm, PIN, passkey, authorize, service, displayed codes, split and coloured prompts" || ko "prompt parsing [$(result bt)]"

echo "== audio effects graph (equalizer, virtualizer, 8D)"
new_home
run_harness services MONOLITH_TEST=audiofx
check "graph built without QML errors" no_qml_errors
[[ $(result audiofx) == "ok,ok,ok,ok,ok neutral=true "* ]] && ok "links and live parameters name existing nodes, the pan stays positive, 0 % is neutral" || ko "audio effects graph [$(result audiofx)]"

echo "== microphone noise suppression (every engine, with and without the equalizer)"
new_home
run_harness services MONOLITH_TEST=micfx
check "chains built without QML errors" no_qml_errors
[[ $(result micfx) == "$(printf 'ok,%.0s' $(seq 15))ok missing=true broken=true params=true" ]] && ok "links, ports, live controls, WebRTC before the filter-chain, unit environment; a missing or broken plugin is left out; settings kept" || ko "noise suppression chains [$(result micfx)]"

echo "== microphone chain unit (FxChain with an engine environment, stub systemctl / pactl / pipewire)"
new_home
stubs=$TMP/stubs; mkdir -p "$stubs"
cat >"$stubs/systemctl" <<'EOF'
#!/bin/sh
echo "systemctl $*" >>"$HOME/calls"
case "$*" in *is-enabled*|*is-active*) exit 1 ;; *Transient*) echo no ;; esac
exit 0
EOF
cat >"$stubs/pactl" <<'EOF'
#!/bin/sh
echo "pactl $*" >>"$HOME/calls"
case "$*" in "get-default-source") echo alsa_input.test ;; "list short sources") printf '1\tmonolith_mic\tPipeWire\n' ;; esac
exit 0
EOF
printf '#!/bin/sh\nexit 0\n' >"$stubs/pipewire"; cp "$stubs/pipewire" "$stubs/journalctl"
chmod +x "$stubs"/*
run_harness services MONOLITH_TEST=micfxunit PATH="$stubs:$PATH"
unit=$HOME_DIR/.config/systemd/user/monolith-micfx.service
check "DPDFNet chain applied without QML errors" no_qml_errors
check "the unit carries the model chosen among the installed ones" grep -qx 'Environment="HUSHMIC_MODEL_PATH=/p/share/hushmic/models/dpdfnet2_48khz_hr.onnx"' "$unit"
check "... and ONNX Runtime, before Restart=" grep -qzE 'Environment="ORT_DYLIB_PATH=/p/lib/hushmic/libonnxruntime.so"[[:space:]]+Restart=on-failure' "$unit"
check "the chain is started and becomes the default input" grep -q 'pactl set-default-source monolith_mic' "$HOME_DIR/calls"
check "the config runs the DPDFNet plugin" grep -q 'label = dpdfnet_mono' "$STATE/micfx.conf"

echo
printf 'passed: %s   failed: %s\n' "$PASS" "$FAIL"
(( FAIL == 0 ))
