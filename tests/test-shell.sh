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
    for d in core services components scripts dash lock capture clip widgets menus modules; do ln -s "$SHELL_DIR/$d" "$h/shell/$d"; done
    # RUN_PREP=<function>: fills the runtime dir before the shell starts (e.g. a recorder already running)
    [[ -n ${RUN_PREP:-} ]] && "$RUN_PREP" "$h/run"
    # STUB_MENU=1: MenuWindow becomes a plain Item (a layer-shell window has no offscreen backend), so a menu's
    # inline components can be built
    if [[ -n ${STUB_MENU:-} ]]; then
        rm "$h/shell/components"; mkdir "$h/shell/components"
        local f
        for f in "$SHELL_DIR"/components/*; do [[ ${f##*/} == MenuWindow.qml ]] || ln -s "$f" "$h/shell/components/"; done
        printf 'import QtQuick\nItem { id: w; property string menu; property var bar; property string screenName; property bool ready: true; readonly property int pad: 8; function scrollTop() {} property int panelWidth: 340; default property Component contentComponent; readonly property Item content: body.item; Loader { id: body; width: w.panelWidth - 16; sourceComponent: w.contentComponent } }\n' >"$h/shell/components/MenuWindow.qml"
    fi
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

echo "== lock screen: the password reaches PAM (lock/LockAuth.qml, a PAM service of the test's own)"
# pam_exec gives the password to the script on stdin (NUL-terminated); only "s3cret" passes
mkdir -p "$TMP/pam"
printf '#!%s\nIFS= read -r -d "" p; [[ $p == s3cret ]]\n' "$(command -v bash)" >"$TMP/pam/check.sh"
chmod +x "$TMP/pam/check.sh"
printf 'auth required pam_exec.so quiet expose_authtok %s\naccount required pam_permit.so\n' "$TMP/pam/check.sh" >"$TMP/pam/monolith-test"
new_home
run_harness lockauth MONOLITH_TEST_PAM_DIR="$TMP/pam"
check "loads without QML errors" no_qml_errors
lexpect() { [[ $(result "$1") == "$2" ]] && ok "$3" || ko "$3 (got '$(result "$1")', want '$2')"; }
lexpect goodBusy true "submit() starts PAM"
lexpect good "true:false:0:true:true" "the right password unlocks, even with the field cleared at once (B-44)"
lexpect goodAccepted true "accepted() is emitted"
lexpect bad "false:true:1:true:true" "a wrong password fails once and clears the buffer"
lexpect badAccepted false "a wrong password does not unlock"
lexpect empty "false:0" "an empty password is not sent"
lexpect emptyBusy false "an empty password does not start PAM"
lexpect retry "true:1" "after a failure the right password unlocks"

echo "== lock screen: settings are read-only in its process (MONOLITH_SETTINGS_READONLY=1)"
new_home
run_harness settings MONOLITH_SETTINGS_READONLY=1 MONOLITH_TEST_CHANGE=1
check "no file: loads without QML errors" no_qml_errors
check "no file: nothing is created" test ! -e "$STATE/settings.json"
new_home
printf '{ "dnd": false, "volumeStep": 7 }\n' >"$STATE/settings.json"
cp "$STATE/settings.json" "$TMP/ro-before"
run_harness settings MONOLITH_SETTINGS_READONLY=1 MONOLITH_TEST_CHANGE=1
[[ $(result volumeStep) == 7 ]] && ok "valid file: values are read" || ko "valid file: values are read"
check "valid file: a change in memory is not written" cmp -s "$STATE/settings.json" "$TMP/ro-before"
new_home
printf '{ "dnd": true,\n' >"$STATE/settings.json"
run_harness settings MONOLITH_SETTINGS_READONLY=1
[[ -z $(find "$STATE" -name 'settings.json.bad-*') ]] && ok "broken file: no copy is made and nothing is written" || ko "broken file: no copy is made and nothing is written"

echo "== dashboard cards: pure helpers (dash/dash.js) and the weather disk cache"
new_home
mkdir -p "$HOME_DIR/.cache/monolith"
fc='{"current":{"temperature_2m":13.4,"apparent_temperature":12,"relative_humidity_2m":80,"is_day":1,"precipitation":0,"weather_code":3,"pressure_msl":1012,"wind_speed_10m":9,"wind_direction_10m":180,"wind_gusts_10m":20,"uv_index":1},"hourly":{"time":["2026-12-08T10:00"],"temperature_2m":[13],"weather_code":[3],"precipitation_probability":[10],"is_day":[1]},"daily":{"time":["2026-12-08"],"weather_code":[3],"temperature_2m_max":[13.2],"temperature_2m_min":[8.1],"precipitation_probability_max":[10],"precipitation_sum":[0],"sunrise":["2026-12-08T07:40"],"sunset":["2026-12-08T17:10"],"uv_index_max":[2]}}'
printf '1700000000000\t|ip\nLisboa\t38.7\t-9.1\n%s\n{}\n' "$fc" >"$HOME_DIR/.cache/monolith/weather.txt"
run_harness dash
check "loads without QML errors" no_qml_errors
[[ $(result greet7en) == "Good morning," && $(result greet13pt) == "Boa tarde," && $(result greet23en) == "Good evening," ]] && ok "greeting by the hour (EN / PT)" || ko "greeting by the hour (EN / PT)"
[[ $(result greet4pt) == "Boa noite," && $(result greet12en) == "Good afternoon," && $(result greet18pt) == "Boa noite," ]] && ok "greeting: the edges (04:00, 12:00, 18:00)" || ko "greeting: the edges (04:00, 12:00, 18:00)"
[[ $(result week20201024) == 43 && $(result week20210103) == 53 && $(result week20261231) == 53 && $(result week20261208) == 50 ]] && ok "ISO week numbers (also across the new year)" || ko "ISO week numbers (also across the new year)"
[[ $(result dateEn) == "Saturday · 24 October · Week 43" && $(result datePt) == "Sábado · 24 de outubro · Semana 43" ]] && ok "date line (EN / PT)" || ko "date line (EN / PT) [$(result dateEn) | $(result datePt)]"
[[ $(result lettersEn) == MTWTFSS && $(result lettersPt) == STQQSSD && $(result idxSat) == 5 && $(result idxSun) == 6 && $(result idxMon) == 0 ]] && ok "week row starts on Monday, today's place in it" || ko "week row starts on Monday, today's place in it"
[[ $(result notif0) == "No notifications" && $(result notif1) == "1 notificação" && $(result notif3) == "3 notifications" ]] && ok "notifications text" || ko "notifications text"
[[ $(result gaugeGpu) == "GPU:42:40" && $(result gaugeCpu) == "CPU:6:50" && $(result gaugeNone) == false ]] && ok "gauge: the GPU while it reports, else the CPU (a sleeping dGPU is -1)" || ko "gauge: the GPU while it reports, else the CPU [$(result gaugeGpu) $(result gaugeCpu)]"
[[ $(result decPt) == "15,1" && $(result decEn) == "15.1" && $(result dash) == "—" && $(result dash54) == "54%" ]] && ok "decimal comma in PT, a dash for unknown readings" || ko "decimal comma in PT, a dash for unknown readings"
[[ $(result freshYes) == true && $(result freshOld) == false && $(result freshNone) == false ]] && ok "weather freshness" || ko "weather freshness"
[[ $(result weatherOk) == true && $(result weatherTemp) == 13 && $(result weatherAt) == 1700000000000 && $(result weatherPlace) == Lisboa ]] && ok "weather: the cached answer is shown with its own time, no request" || ko "weather: the cached answer is shown with its own time [$(result weatherOk) $(result weatherTemp) $(result weatherAt)]"
new_home
mkdir -p "$HOME_DIR/.cache/monolith"
printf '1700000000000\tPorto|\nLisboa\t38.7\t-9.1\n%s\n{}\n' "$fc" >"$HOME_DIR/.cache/monolith/weather.txt"
run_harness dash
[[ $(result weatherOk) == false ]] && ok "weather: a cache made for another place is ignored" || ko "weather: a cache made for another place is ignored"
new_home
run_harness dash MONOLITH_TEST_SAVE=1
[[ $(head -n 1 "$HOME_DIR/.cache/monolith/weather.txt" 2>/dev/null) == $'123\t|ip' ]] && ok "weather: an answer is saved with its time and place setting" || ko "weather: an answer is saved with its time and place setting"
new_home
run_harness dash MONOLITH_TEST_SAVE=1 MONOLITH_SETTINGS_READONLY=1
check "weather: the lock screen's process saves nothing" test ! -e "$HOME_DIR/.cache/monolith/weather.txt"

echo "== capture: helpers (capture/shot.js), folders, recording state, the overlay's crop"
new_home
mkdir -p "$HOME_DIR/.config"
printf 'XDG_PICTURES_DIR="$HOME/Imagens"\nXDG_VIDEOS_DIR="$HOME"\n' >"$HOME_DIR/.config/user-dirs.dirs"
# a 10 x 8 frame whose every pixel tells where it is (r = 20x, g = 30y, b = 100)
python3 - "$TMP/frame.ppm" <<'PY'
import sys
w, h = 10, 8
px = bytes(v for y in range(h) for x in range(w) for v in (20 * x, 30 * y, 100))
open(sys.argv[1], "wb").write(b"P6\n%d %d\n255\n" % (w, h) + px)
PY
run_harness capture MONOLITH_TEST_FRAME="$TMP/frame.ppm" MONOLITH_TEST_CROP="$TMP/crop.png"
check "loads without QML errors" no_qml_errors
[[ $(result nameDefault) == 2026-12-08_09-05-07.png && $(result nameF) == shot_2026-12-08_09-05-07.png && $(result nameLit) == 'a%b%q.mp4' ]] && ok "file names from the pattern (%F %T %%, unknown codes kept)" || ko "file names from the pattern [$(result nameDefault) $(result nameF) $(result nameLit)]"
[[ $(result nameSlash) == 2026-x.png && $(result nameEmpty) == 2026-12-08_09-05-07 ]] && ok "file names: no path or hidden file can be made, an empty pattern is the default" || ko "file names: no path or hidden file [$(result nameSlash) $(result nameEmpty)]"
[[ $(result udPictures) == /h/Imagens && -z $(result udVideos) && -z $(result udMusic) ]] && ok "user-dirs.dirs: a folder is read, one pointing at HOME (switched off) is not" || ko "user-dirs.dirs [$(result udPictures) $(result udVideos)]"
[[ $(result home1) == /h/Shots && $(result home2) == /h/x && $(result home3) == /abs/p && $(result home4) == '/h/Shots|' ]] && ok "~, \$HOME and relative paths in a folder setting" || ko "~, \$HOME and relative paths in a folder setting [$(result home1) $(result home2) $(result home3) $(result home4)]"
[[ $(result args1) == '-f 60 -q ultra -cursor yes -k hevc -a default_output|default_input' ]] && ok "recorder options: both audio sources merged, codec, quality" || ko "recorder options [$(result args1)]"
[[ $(result args2) == '-f 30 -q very_high -cursor no' && $(result args3) == '-f 60 -q high -cursor yes -k av1 -a default_input' ]] && ok "recorder options: no audio, auto codec, unknown quality and fps fall back" || ko "recorder options: fallbacks [$(result args2) | $(result args3)]"
[[ $(result box) == 1920,0,2048,1152 && $(result boxTurned) == 1080 ]] && ok "monitor box in layout pixels (scale, rotation)" || ko "monitor box [$(result box) $(result boxTurned)]"
[[ $(result wins) == float,tiled-new,tiled-old && $(result winClip) == 10,10,900,1142 ]] && ok "window mode: this workspace only, no hidden ones, floating and recent on top, clipped to the monitor" || ko "window mode [$(result wins) $(result winClip)]"
[[ $(result hitFloat) == float && $(result hitNone) == null && $(result layout) == DP-1:5 && $(result layoutBad) == null ]] && ok "window under the pointer; hyprctl output parsed (garbage gives nothing)" || ko "window under the pointer / layout [$(result hitFloat) $(result layout)]"
[[ $(result crop) == 13,6,126,1434 && $(result grim) == '1930,20 300x200' && $(result gsr) == 300x200+1930+20 ]] && ok "selection -> frame pixels (scale 1.25, kept inside), grim / recorder geometry" || ko "selection geometry [$(result crop) $(result grim) $(result gsr)]"
[[ $(result rect) == '{"x":10,"y":5,"width":40,"height":35}' && $(result clampOut) == 0 && $(result hex) == '#FF08AB' ]] && ok "drag rectangle, clamping, colour hex" || ko "drag rectangle, clamping, colour hex [$(result rect) $(result hex)]"
[[ $(result dur) == '1:05|1:02:05|0:00' && $(result next) == 3,0 ]] && ok "recording time, mode cycling" || ko "recording time, mode cycling [$(result dur) $(result next)]"
[[ $(result pictures) == "$HOME_DIR/Pictures/Screenshots" && $(result videos) == "$HOME_DIR/Videos" ]] && ok "folders: ~/Pictures/Screenshots (not the XDG pictures folder), else ~/Videos" || ko "folders [$(result pictures) $(result videos)]"
[[ $(result kinds) == window,window,screen && $(result kindsRegion) == region,screen ]] && ok "monolith-shots --kind: a window picked is a window capture even filling the monitor" || ko "monolith-shots --kind [$(result kinds) | $(result kindsRegion)]"
[[ $(result recording) == false ]] && ok "no recorder running: not recording" || ko "no recorder running: not recording"
# the crop is exact: 5 x 4 pixels from 3,2, colours untouched (PNG read with the standard library)
crop_exact() {
    python3 - "$TMP/crop.png" <<'PY'
import struct, sys, zlib
d = open(sys.argv[1], "rb").read()
pos, idat, w, h, ct = 8, b"", 0, 0, 0
while pos < len(d):
    n, t = struct.unpack(">I4s", d[pos:pos + 8])
    c = d[pos + 8:pos + 8 + n]
    if t == b"IHDR":
        w, h, bd, ct = struct.unpack(">IIBB", c[:10])
    elif t == b"IDAT":
        idat += c
    pos += 12 + n
raw, bpp = zlib.decompress(idat), {2: 3, 6: 4}[ct]
rows, prev, i = [], bytearray(w * bpp), 0
for _ in range(h):
    f, line = raw[i], bytearray(raw[i + 1:i + 1 + w * bpp]); i += 1 + w * bpp
    for x in range(len(line)):
        a = line[x - bpp] if x >= bpp else 0
        b = prev[x]; c = prev[x - bpp] if x >= bpp else 0
        p = a + b - c; pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
        line[x] = (line[x] + [0, a, b, (a + b) // 2, a if pa <= pb and pa <= pc else b if pb <= pc else c][f]) & 255
    rows.append(line); prev = line
ok = (w, h) == (5, 4) and all(tuple(rows[y][x * bpp:x * bpp + 3]) == (20 * (x + 3), 30 * (y + 2), 100) for y in range(4) for x in range(5))
sys.exit(0 if ok else 1)
PY
}
[[ $(result cropSaved) == true ]] && check "the overlay's crop: exact size and pixels, nothing scaled" crop_exact || ko "the overlay's crop: the grab was not saved"
new_home
mkdir -p "$HOME_DIR/.local/state/quickshell-monolith"
printf '{"captureDir":"~/Shots/","recordDir":"/srv/rec"}' >"$HOME_DIR/.local/state/quickshell-monolith/settings.json"
# the fake recorder takes SIGINT back (a background job of a script ignores it; gpu-screen-recorder does not)
rec_prep() { python3 -c 'import signal, time; signal.signal(signal.SIGINT, signal.SIG_DFL); time.sleep(30)' & echo $! >"$1/monolith-gsr.pid"; printf '1700000000000\t/x/v.mp4\n' >"$1/monolith-gsr.info"; echo $! >"$TMP/rec.pid"; }
RUN_PREP=rec_prep run_harness capture MONOLITH_TEST_STOP=1
[[ $(result pictures) == "$HOME_DIR/Shots" && $(result videos) == /srv/rec ]] && ok "folders: the settings win (~ expanded, trailing / dropped)" || ko "folders: the settings win [$(result pictures) $(result videos)]"
[[ $(result recording) == true && $(result recFile) == /x/v.mp4 && $(result recSince) == 1700000000000 ]] && ok "a recorder already running (pid file, from toggle-gsr.sh too) is picked up with its file and start" || ko "a running recorder is picked up [$(result recording) $(result recFile) $(result recSince)]"
[[ $(result cardKind) == video && $(result cardShown) == true && $(result cardPath) == /x/v.mp4 ]] && ok "stopping shows the video's card" || ko "stopping shows the video's card [$(result cardKind) $(result cardShown)]"
rec_gone() { ! kill -0 "$(cat "$TMP/rec.pid")" 2>/dev/null; }
sleep 0.5
check "stopping interrupts the recorder" rec_gone
kill "$(cat "$TMP/rec.pid")" 2>/dev/null || true

echo "== clipboard: helpers (clip/clip.js), the service with a fake cliphist (tests/fake-cliphist.py)"
new_home
mkdir -p "$TMP/clipbin" "$HOME_DIR/.local/state/monolith"
ln -sf "$ROOT/tests/fake-cliphist.py" "$TMP/clipbin/cliphist"
export FAKE_CLIPHIST_DB="$TMP/clip-db.json"
rm -f "$FAKE_CLIPHIST_DB"
# a 4 x 3 PNG (standard library), then five copies: text, image, link, several lines, colour (ids 1..5)
python3 - "$TMP/clip.png" <<'PY'
import struct, sys, zlib
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
raw = b"".join(b"\0" + bytes([200, 30, 30] * 4) for _ in range(3))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 4, 3, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
PY
clip_store() { "$TMP/clipbin/cliphist" store; }
printf 'keep me' | clip_store; clip_store <"$TMP/clip.png"; printf 'https://quickshell.org' | clip_store
printf 'line one\nline two\n  indented\n' | clip_store; printf '#D71921' | clip_store
printf '1700000000000\t5\n' >"$HOME_DIR/.local/state/monolith/clip-times"
run_harness clip PATH="$TMP/clipbin:$PATH" FAKE_CLIPHIST_DB="$FAKE_CLIPHIST_DB"
check "loads without QML errors" no_qml_errors
[[ $(result kinds) == image,file,file,file,color,color,link,link,code,code,text,text,code,code ]] && ok "type detection: image, file (binary, uri-list, path), colour, link, code (commands, two signs), text" || ko "type detection [$(result kinds)]"
[[ $(result colors) == '#aabbcc,#d71921,#80112233,#80ff0000,,' ]] && ok "colours: #rgb, #rrggbb, CSS #rrggbbaa, rgba(); out of range / not hex refused" || ko "colours [$(result colors)]"
[[ $(result image) == '{"size":"1.5 MiB","fmt":"jpeg","w":1920,"h":1080}' && $(result parse) == '[{"id":"12","preview":"hello"},{"id":"7","preview":"a\tb"}]' ]] && ok "cliphist list and image previews parsed" || ko "cliphist list / image preview [$(result image) $(result parse)]"
[[ $(result filters) == 'https|note|[[ bi|Hello / note|Hello / https / [[ bi / note / Hello / https' ]] && ok "filters (all, text, links, images, pinned) and search (every word, the type too)" || ko "filters and search [$(result filters)]"
[[ $(result times) == '{"5":2000}' && $(result ago) == 'now,5min,2h,3d,3sem,' && $(result bytes) == '12 B,1.5 KiB,3 MiB' ]] && ok "times file, age (EN / PT), sizes" || ko "times, age, sizes [$(result times) $(result ago) $(result bytes)]"
[[ $(result paste) == 'CTRL SHIFT,CTRL SHIFT,CTRL,CTRL SHIFT,CTRL' ]] && ok "paste keys: Ctrl+Shift+V in terminals (known ones and the configured one), Ctrl+V elsewhere" || ko "paste keys [$(result paste)]"
[[ $(result merge) == 'p:k2:true:9,p:k1:true:5,h:2:false:42' && $(result meta) == '800×240 · PNG · 21 KiB · 2m' && $(result list) == '["foo","bar","baz"]' ]] && ok "pins first and the history without their copies; entry details; ignored-apps list" || ko "merge / meta / list [$(result merge) $(result meta)]"
[[ $(result available) == true && $(result svcCount) == 5 && $(result svcKinds) == color,text,link,image,text && $(result svcTime) == 1700000000000 ]] && ok "service: cliphist listed newest first, with types and the copy time" || ko "service: listing [$(result svcCount) $(result svcKinds) $(result svcTime)]"
[[ $(result full) == '"line one\nline two\n  indented\n"' ]] && ok "service: the full text of an entry (lines kept)" || ko "service: full text [$(result full)]"
clip_thumb() { local f; f=$(result thumb); [[ $f == */monolith-clip/thumbs/2.png ]] && cmp -s "${f%/monolith-clip/*}/kept.png" "$TMP/clip.png"; }
check "service: an image is decoded into the runtime folder on demand" clip_thumb
[[ $(result pinned) == 'keep me' && $(result pinFirst) == 'true:keep me' && $(result dupHidden) == 1 ]] && ok "service: a pin goes on top, its copy in the history is not listed twice" || ko "service: pin [$(result pinned) $(result pinFirst) $(result dupHidden)]"
[[ $(result afterDelete) == '#D71921|line one line two indented|[[ binary data 73 B png 4x3 ]]|keep me' ]] && ok "service: delete removes the entry from cliphist" || ko "service: delete [$(result afterDelete)]"
[[ $(result afterWipe) == '0:keep me' && $(result afterUnpin) == '0:0' ]] && ok "service: clearing keeps the pins; unpinning removes the pin" || ko "service: wipe / unpin [$(result afterWipe) $(result afterUnpin)]"
clip_pins_clean() { [[ $(jq -c . "$HOME_DIR/.local/share/monolith/clip-pins/index.json") == '[]' && $(find "$HOME_DIR/.local/share/monolith/clip-pins" -type f | wc -l) == 1 ]]; }
check "service: no pin file left after unpinning (index.json only)" clip_pins_clean
unset FAKE_CLIPHIST_DB

echo "== desktop widgets: the model (widgets/model.js) and the migration of saved widgets (services/Widgets.qml)"
new_home
# widgets saved by the old version: size 0..2 instead of w / h; one of a type this version does not know
cat >"$STATE/settings.json" <<'JSON'
{ "widgets": [
  { "uid": "u1", "type": "clock", "screen": "x", "workspace": 1, "x": 8, "y": 8, "size": 0 },
  { "uid": "u2", "type": "clock", "screen": "x", "workspace": 1, "x": 8, "y": 160, "size": 1 },
  { "uid": "u3", "type": "media", "screen": "x", "workspace": 3, "x": 40, "y": 200, "size": 2, "custom": "x" },
  { "uid": "u4", "type": "system", "screen": "x", "workspace": 1, "x": 400, "y": 8, "size": 1 },
  { "uid": "u5", "type": "lyrics", "screen": "x", "workspace": 1, "x": 400, "y": 200 },
  { "uid": "u9", "type": "gone", "size": 1, "keep": true }
] }
JSON
run_harness widgets
check "widgets: no QML errors" no_qml_errors
expect() { [[ $(result "$1") == "$2" ]] && ok "widgets: $3" || ko "widgets: $3 (got '$(result "$1")', want '$2')"; }
expect presetClock "256x104,320x128,416x168" "the S / M / L presets give the old sizes (clock)"
expect presetMedia "256x80,320x104,416x136" "the S / M / L presets give the old sizes (media)"
expect presetLyrics "256x160,320x200,416x264" "the S / M / L presets give the old sizes (lyrics)"
expect presetK "0.8,1,1.3" "the presets draw the content at the old factors"
expect presetLayout "normal/normal/normal,normal/normal/normal,normal/normal/normal,normal/normal/normal,normal/normal/normal" "the presets keep the normal layout"
expect presetFits true "every preset is within its type's limits"
expect fitMin "200x88" "a free size is kept above the type's minimum"
expect fitMax "720x320" "a free size is kept below the type's maximum"
expect fitCircle "300x300" "a circle is 1:1"
expect fitPill "240x160" "a pill is at least 1.5:1"
expect keepRatio "400x160" "the preferred ratio is kept"
expect layouts "compact,normal,expanded" "breakpoints: compact / normal / expanded"
expect minCompact "clock:compact,system:compact,weather:compact,media:compact,lyrics:compact" "every type is compact at its minimum size"
expect shapeFallback "rect,pill" "a shape the type does not have falls back to its first"
expect radius "100,50,16,4" "radius: circle, pill, theme, own"
expect normalize "416x168,0,12,rect,glass,1,null,false,true,7,true,0,false" "normalize fills defaults, keeps unknown fields, fixes bad values"
expect nextZ 6 "a new widget goes in front"
expect migrateOnce 'true,false,256x104,{"uid":"u2","type":"gone","size":1,"keep":true}' "migration runs once and keeps unknown types as they are"
expect dims "320x128,416x168,480x160,1.5,expanded" "Widgets.dims of a type, a preset and a free size"
expect sizeOf "0,-1" "a preset size is recognised, a free one is not"
expect saved "u1:256x104:rect:glass,u2:320x128:rect:glass,u3:416x136:rect:glass,u4:320x128:rect:glass,u5:320x200:rect:glass,u9:-:-:-" "saved widgets migrated at start, same sizes, nothing lost"
expect savedKept 'x,40,200,3,{"cover":true,"progress":true,"controls":true}' "migration keeps position, workspace and unknown fields, fills options"
expect savedUnknown '{"keep":true,"size":1,"type":"gone","uid":"u9"}' "a widget of an unknown type is kept untouched"
expect setSize "720x88" "a free resize is clamped to the type's limits"
expect setShape "rect,320x128" "a shape the type does not have is refused"
expect setOption "false,true" "an option changes alone"
expect resize "256x104,0" "the S preset still works"
check "widgets: settings.json was written in the new format" jq -e '[.widgets[] | select(.type != "gone") | has("size")] | any | not' "$STATE/settings.json"
check "widgets: settings.json keeps the unknown type" jq -e '.widgets | map(.uid) | index("u9") != null' "$STATE/settings.json"
check "widgets: settings.json has the changed size" jq -e '.widgets[0].w == 720 and .widgets[0].h == 88' "$STATE/settings.json"

echo "== tray menu: texts, order, meters, submenus and a menu that changes (fake tray apps on a private bus)"
if python3 -c 'import gi; gi.require_version("Gio", "2.0")' 2>/dev/null; then
tray_files() {
    TRAYDIR="$TMP/tray-$RANDOM"; mkdir -p "$TRAYDIR"; cp "$ROOT/tests/fake-tray.py" "$TRAYDIR/"
    cat >"$TRAYDIR/one.json" <<'JSON'
[{"delay": 60}, {"label": "Show"}, {"type": "separator"}, {"label": "Plan", "enabled": false},
 {"label": "Five hours: 1%", "enabled": false}, {"label": "Weekly: 16% · resets on 23 Dec, 9:00", "enabled": false},
 {"type": "separator"}, {"label": "Quota", "enabled": false}, {"label": "Dark", "toggle-type": "checkmark", "toggle-state": 1},
 {"label": "More", "children": [{"label": "Alpha"}, {"label": "Deeper", "children": [{"label": "Bottom"}]}]},
 {"type": "separator"}, {"label": "_Quit"}, {"type": "separator"}]
JSON
    printf '[{"label": "Volume 50%%", "enabled": false}, {"label": "A very long entry that goes on and on, well past the widest panel"}]\n' >"$TRAYDIR/two.json"
    printf '[{"label": "Fresh"}]\n' >"$TRAYDIR/one-b.json"
    printf '[]\n' >"$TRAYDIR/empty.json"
}
trexpect() { [[ $(result "$1") == "$2" ]] && ok "tray menu ($3): $4" || ko "tray menu ($3): $4 (got '$(result "$1")', want '$2')"; }
tray_common() {
    check "tray menu ($1): loads without QML errors" no_qml_errors
    trexpect root "Five hours: 1%,Weekly: 16% · resets on 23 Dec, 9:00,-,Show,-,Quota,Dark,More,-,Quit|First app|Plan" "$1" "the info block first, its plain text in the header, no stray separators"
    trexpect kinds "meter,meter,separator,item,separator,item,item,item,separator,item" "$1" "what each entry is drawn as"
    trexpect size "true/true" "$1" "300 to 380 px wide, as tall as its rows"
}
new_home; tray_files
STUB_MENU=1 run_harness tray MONOLITH_TEST_TRAY="$TRAYDIR"
trexpect theme "default" default "the default theme is on"
tray_common default
trexpect clean "Quit|Exit|Save & exit|Salvar & sair|R&D|AT&T|my_file|_x|a b|Save As & go" default "shortcut marks removed, real & and _ kept"
trexpect meter "Limite de 5 horas/0/|Semanal · todos os modelos/16/reinicia em 23 de dez., 9:00|no|no|X/100/|no|no|no|A: B/7/|no|no" default "only '<label>: <0-100>%[ · detail]' is a meter"
trexpect lift "A: 1%,B: 2%,-,Show,-,Quit|Pro" default "an info block moves up, its only plain text to the header"
trexpect liftTwo "Pro,x,A: 1%,-,Show,-,Quit|" default "two plain texts stay in the block"
trexpect liftFirst "A: 1%,-,Quit|" default "a block that is already first stays"
trexpect liftMixed "A: 1%,Open,-,Quit|" default "a group with a clickable item is no info block"
trexpect noLift "Show,-,Pro,A: 1%|" default "a submenu keeps its order"
trexpect edges "a,-,b|" default "no separator first, last or twice"
trexpect onlySeps "|" default "only separators: nothing"
if [[ $(result clicks) == skip ]]; then echo "  skip  tray icons: QtTest is needed for the clicks"
else
    trexpect clicks "one1,two2L,-L,two2L,two2L" default "right click: opens, moves to another icon, closes on the same one; the icon stays lit while open"
    [[ $(tr '\n' ' ' <"$TRAYDIR/two.log" 2>/dev/null) == "Activate SecondaryActivate Scroll " ]] && ok "tray menu (default): left, middle and wheel still go to the app" || ko "tray menu (default): left, middle and wheel still go to the app (got '$(tr '\n' ' ' <"$TRAYDIR/two.log" 2>/dev/null)')"
fi
trexpect items "true/true" default "both fake apps are in the tray"
trexpect early "false" default "no panel before the menu arrives"
trexpect open "tray/true/true" default "a click opens the item's menu"
trexpect lead "24" default "room for the check box"
trexpect live "Five hours: 42%/false" default "an entry that changes is updated in place and stays disabled"
trexpect held "true/true" default "the panel keeps its size while another menu loads"
trexpect sub "Alpha,Deeper|More/1" default "a submenu replaces the content"
trexpect deep "Bottom/2" default "a second level"
trexpect back "Alpha,Deeper/1" default "back goes up one level"
trexpect switch "tray|Volume 50%,A very long entry that goes on and on, well past the widest panel|two|0|110|380|0" default "another icon: one click changes content (at the root), anchor and width; no title: the id"
trexpect again "/true" default "the same icon again closes"
trexpect reopen "0/First app" default "reopening starts at the root"
trexpect disabled "tray" default "a disabled item does nothing"
trexpect layout "Fresh|true" default "a new layout replaces the entries"
trexpect click "true" default "a click closes the menu"
[[ $(cat "$TRAYDIR/one.log" 2>/dev/null) == "1 Fresh" ]] && ok "tray menu (default): only the clicked entry was triggered" || ko "tray menu (default): only the clicked entry was triggered (got '$(cat "$TRAYDIR/one.log" 2>/dev/null)')"
trexpect empty "|true|true" default "an empty menu says so"
trexpect gone "/true" default "the app quits: the menu closes"
trexpect orphan "" default "no item: nothing opens"
new_home; tray_files
mkdir -p "$HOME_DIR/.config/monolith"
printf '{ "defaults": { "enabled": true, "monochrome": true }, "palette": {} }\n' >"$HOME_DIR/.config/monolith/nothing.json"
printf '{ "nothingLookDone": true }\n' >"$STATE/settings.json"
STUB_MENU=1 run_harness tray MONOLITH_TEST_TRAY="$TRAYDIR"
trexpect theme "nothing" Nothing "the Nothing theme is on"
tray_common Nothing
else echo "  skip  tray menu: python3-gobject is needed"; fi

echo
printf 'passed: %s   failed: %s\n' "$PASS" "$FAIL"
(( FAIL == 0 ))
