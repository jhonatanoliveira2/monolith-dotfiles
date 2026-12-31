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
    for d in core services components scripts dash lock capture clip widgets settings menus modules polkit; do ln -s "$SHELL_DIR/$d" "$h/shell/$d"; done
    # RUN_PREP=<function>: fills the runtime dir before the shell starts (e.g. a recorder already running)
    [[ -n ${RUN_PREP:-} ]] && "$RUN_PREP" "$h/run"
    # STUB_MENU=1: MenuWindow becomes a plain Item (a layer-shell window has no offscreen backend), so a menu's
    # inline components (e.g. StatsMenu.Metric) can be built
    if [[ -n ${STUB_MENU:-} ]]; then
        rm "$h/shell/components"; mkdir "$h/shell/components"
        local f
        for f in "$SHELL_DIR"/components/*; do [[ ${f##*/} == MenuWindow.qml ]] || ln -s "$f" "$h/shell/components/"; done
        printf 'import QtQuick\nItem { id: w; property string menu; property var bar; property string screenName; property bool ready: true; readonly property int pad: 8; function scrollTop() {} property int panelWidth: 340; property int maxHeight: 640; property bool hoverScroll; property bool hoverKeep; property bool topCenter; default property Component contentComponent; readonly property Item content: body.item; Loader { id: body; width: w.panelWidth - 16; sourceComponent: w.contentComponent } }\n' >"$h/shell/components/MenuWindow.qml"
    fi
    LOG="$h/log"
    env -i PATH="$PATH" HOME="${HOME_DIR:-$h/home}" XDG_RUNTIME_DIR="$h/run" LANG=C.UTF-8 QT_QPA_PLATFORM=offscreen \
        DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent "$@" \
        timeout "${RUN_TIMEOUT:-20}" dbus-run-session -- "$QS" -p "$h/shell" >"$LOG" 2>&1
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
[[ $(result micfx) == "$(printf 'ok,%.0s' $(seq 13))ok missing=true broken=true params=true" ]] && ok "links, ports, live controls, WebRTC before the filter-chain, unit environment; a missing or broken plugin is left out; settings kept" || ko "noise suppression chains [$(result micfx)]"
[[ $(result micfxGone) == rnnoise/true ]] && ok "a saved engine that no longer exists falls back to RNNoise" || ko "a saved engine that no longer exists falls back to RNNoise [$(result micfxGone)]"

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

echo "== lock screen: the panel of the default theme (lock/LockPanel.qml) and its helpers (lock/panel.js)"
# the shell's IPC, answered by a stub that notes what it was asked
mkdir -p "$TMP/lockbin"
cat >"$TMP/lockbin/quickshell" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$HOME/ipc.log"
case "$*" in
    *"notifs list") echo '[{"id":2,"app":"Chat","icon":"","summary":"Ana","body":"the secret","critical":false,"time":1}]' ;;
    *"notifs count") echo 3 ;;
    *listen*) exec sleep 20 ;;
esac
EOF
chmod +x "$TMP/lockbin/quickshell"
lockfiles() {
    mkdir -p "$HOME_DIR/.cache/t"
    printf x >"$HOME_DIR/.cache/t/good #1.png"
    mkfifo "$HOME_DIR/.cache/t/pipe"
    ln -s /etc/passwd "$HOME_DIR/.cache/t/link"
    # a link to a file whose path has a line break: its second line reads as the path of the pipe
    local d="$HOME_DIR/.cache/t"
    mkdir -p "$d/x"$'\n'"$d"
    printf x >"$d/x"$'\n'"$d/pipe"
    ln -s "$d/x"$'\n'"$d/pipe" "$d/lines"
}
new_home; lockfiles
run_harness lockpanel MONOLITH_SETTINGS_READONLY=1 PATH="$TMP/lockbin:$PATH"
check "loads without QML errors" no_qml_errors
lexpect skins "1/1,0/0" "the main monitor shows the panel and the only password field; the other one neither"
lexpect open "1,1,0,1,1,1,1,1,0" "the entrance ends with everything in place and the padlock gone"
lexpect cards 5 "five level cards"
lexpect clock 1 "the time is on screen, with or without a battery"
lexpect sway true "the liquids sway"
lexpect typed "ab:1,1,0,1,1,1,1,1,0" "typing during the entrance is kept and ends it at once"
lexpect left "0,0,1,0,1,1,1,1,1" "unlock: the panel is gone and the padlock open"
lexpect defocus 0 "... and the desktop is back in focus"
check "lock.qml waits for the panel to leave" grep -q 'interval: Theme.dur(580) + 20;' "$SHELL_DIR/lock.qml"
lexpect group "A2truefalse,B1falsetrue" "notifications: one group per app, new since the lock, critical"
lexpect groupNone 0 "notifications: no list yet"
lexpect line "Hi: there|Hi! there|x" "notifications: summary and body in one line"
lexpect agoPt "|agora|há 3 min|há 1 h|há 2 d" "notifications: age in PT, nothing when it is unknown"
lexpect agoEn "now|3 min ago|1 h ago" "notifications: age in EN"
lexpect plain "a 1 < 2 &<i>/c" "notifications: the markup is removed, a plain < stays"
lexpect iconOf "x|y|/c.png|d" "notifications: an icon the lock screen's process can load"
lexpect icons "firefox|||||" "notifications: an icon name is only a name"
lexpect paths "/a/b.png|/a/b c.png|||||" "local files: a path or a file:// address, nothing from the network"
lexpect inside "true|false|false|false" "local files: inside a folder, not merely alike"
lexpect fileUrl "file:///a/b%20c%231%3F.png" "local files: # and ? stay in the name"
lexpect files "file://~good%20%231.png||||||file://~good%20%231.png" "local files: only a regular file in an expected folder (no pipe, no other folder, no link out of it, no line break), else the next one"
lexpect notifs "Chat:the secret/1" "notifications: their text is shown by default"
lexpect pills "Limpar:true" "notifications: Clear, and no Silent while it is off"
lexpect hidden 0 "notifications: hiding them takes the texts away at once"
lexpect forecast "00:00|15:00|12 AM|12 PM|3 PM" "weather: the forecast hours in 24 h and 12 h"
lexpect times "00:05|09:05|12:05|13:05" "the time in 24 h"
lexpect list true "notifications: the list for the lock screen is JSON"
lexpect rate "0 B/s|999 B/s|1,5 KB/s|1.5 KB/s|20 KB/s|0 B/s" "network: rates in EN / PT"
lexpect level "0.12|0.62|0.12" "network: the level stays inside the card"
lexpect net "110/44" "network: only the physical links count"
lexpect hours "15,18,21,00" "weather: the next forecasts, past ones skipped"
lexpect units "1.5G|1,5G|01:05|1:02:05|00:00" "disk and track times"
new_home
run_harness lockpanel MONOLITH_SETTINGS_READONLY=1 MONOLITH_TEST_STILL=1
lexpect open "1,1,0,1,1,1,1,1,0" "animations off: the panel is there at once"
lexpect tilt true "animations off: the liquids are level"
lexpect sway false "animations off: ... and still"
lexpect left "0,0,1,0,1,1,1,1,1" "animations off: unlock ends in the same state"
new_home
printf '{ "lockNotifs": false, "clock24": false, "dnd": true, "language": "pt" }\n' >"$STATE/settings.json"
run_harness lockpanel MONOLITH_SETTINGS_READONLY=1 PATH="$TMP/lockbin:$PATH"
check "notifications hidden: loads without QML errors" no_qml_errors
lexpect notifs "/0" "notifications hidden: no text on the lock screen"
check "notifications hidden: their text is not even asked for" bash -c '! grep -q "notifs list" "$1" && grep -q "notifs count" "$1"' _ "$HOME_DIR/ipc.log"
lexpect notifsText "Notificações|3 notificações" "notifications hidden: how many there are"
lexpect pills "Silêncio:false" "notifications: Silent shows its state and cannot be pressed"
check "notifications: nothing on the lock screen changes Silent" bash -c '! grep -rqE "\"dnd\"|Settings.dnd *= " "$1"' _ "$SHELL_DIR/lock"
lexpect times "12:05 AM|9:05 AM|12:05 PM|1:05 PM" "the time in 12 h, with AM / PM"

echo "== lock screen: the Nothing theme, over the wallpaper (lock/LockNothing.qml)"
nothing_home() { # nothing_home [settings json]
    new_home
    mkdir -p "$HOME_DIR/.config/monolith"
    printf '{ "defaults": { "enabled": true, "monochrome": true }, "palette": {} }\n' >"$HOME_DIR/.config/monolith/nothing.json"
    printf '%s\n' "${1:-{\}}" >"$STATE/settings.json"
}
nothing_wall() { # a 2 x 2 picture (a # in its name), and the note lock.sh leaves with its path
    printf 'P3\n2 2\n255\n90 90 90  200 200 200  30 30 30  120 120 120\n' >"$HOME_DIR/wall #1.ppm"
    printf '%s' "$HOME_DIR/wall #1.ppm" >"$HOME_DIR/a.wall"
}
nothing_home '{ "nothingLookDone": true }'; nothing_wall
run_harness locknothing MONOLITH_SETTINGS_READONLY=1 PATH="$TMP/lockbin:$PATH"
check "Nothing lock: loads without QML errors" no_qml_errors
lexpect theme true "Nothing lock: the theme is on"
lexpect fields "1,0" "Nothing lock: the only password field is on the main monitor"
lexpect wall "true,false" "Nothing lock: the wallpaper noted by lock.sh is the background"
lexpect dots "false,true" "Nothing lock: the dot grid only where there is no wallpaper to show"
lexpect open "1,1,0,1,1,0" "Nothing lock: the entrance ends with everything lit and the padlock gone"
lexpect leds 75 "Nothing lock: the padlock is drawn shut, LED by LED"
lexpect defocusIn 1 "Nothing lock: ... over the softened wallpaper"
lexpect typed "ab:1,1,0,1,1,0" "Nothing lock: typing during the entrance is kept and ends it at once"
lexpect left "0,0,1,0,1,1" "Nothing lock: unlock closes it all and opens the padlock"
lexpect defocusOut 0 "Nothing lock: ... and the wallpaper is back in focus"
nothing_home '{ "nothingLookDone": true }'; nothing_wall
run_harness locknothing MONOLITH_SETTINGS_READONLY=1 MONOLITH_TEST_STILL=1 PATH="$TMP/lockbin:$PATH"
lexpect open "1,1,0,1,1,0" "Nothing lock, animations off: everything is there at once"
lexpect left "0,0,1,0,1,1" "Nothing lock, animations off: unlock ends in the same state"

echo "== center menu: the Nothing theme says what the default one says"
for th in default nothing; do
    if [[ $th == nothing ]]; then nothing_home '{ "nothingLookDone": true, "language": "en" }'
    else new_home; printf '{ "language": "en" }\n' >"$STATE/settings.json"; fi
    STUB_MENU=1 run_harness centernothing
    check "center menu ($th): loads without QML errors" no_qml_errors
    lexpect theme "$th" "center menu ($th): the theme under test"
    lexpect command "Enter here  ·  Shift+Enter terminal" "center menu ($th): the shortcuts apart from the prompt"
    lexpect today 1 "center menu ($th): Today, in words"
    lexpect percent 3 "center menu ($th): the three meters show their unit"
    lexpect weeks5 5 "center menu ($th): no week made only of next month's days"
    lexpect weeks6 6 "center menu ($th): six weeks when the month needs them"
    lexpect busy 1 "center menu ($th): an app at 0.0% is left out"
    lexpect free 1 "center menu ($th): the free memory in the title"
    lexpect peak 1 "center menu ($th): the network peak is named"
    lexpect rain "false,false,true,true" "center menu ($th): a chance of rain below 10% is not shown"
    lexpect humidity 1 "center menu ($th): the tile is called Humidity"
done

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
rec_prep() { bash -c 'exec -a gpu-screen-recorder python3 -c "$0"' 'import signal, time; signal.signal(signal.SIGINT, signal.SIG_DFL); time.sleep(30)' & echo $! >"$1/monolith-gsr.pid"; printf '1700000000000\t/x/v.mp4\n' >"$1/monolith-gsr.info"; echo $! >"$TMP/rec.pid"; }
RUN_PREP=rec_prep run_harness capture MONOLITH_TEST_STOP=1
[[ $(result pictures) == "$HOME_DIR/Shots" && $(result videos) == /srv/rec ]] && ok "folders: the settings win (~ expanded, trailing / dropped)" || ko "folders: the settings win [$(result pictures) $(result videos)]"
[[ $(result recording) == true && $(result recFile) == /x/v.mp4 && $(result recSince) == 1700000000000 ]] && ok "a recorder already running (pid file, from toggle-gsr.sh too) is picked up with its file and start" || ko "a running recorder is picked up [$(result recording) $(result recFile) $(result recSince)]"
[[ $(result cardKind) == video && $(result cardShown) == true && $(result cardPath) == /x/v.mp4 ]] && ok "stopping shows the video's card" || ko "stopping shows the video's card [$(result cardKind) $(result cardShown)]"
rec_gone() { ! kill -0 "$(cat "$TMP/rec.pid")" 2>/dev/null; }
sleep 0.5
check "stopping interrupts the recorder" rec_gone
kill "$(cat "$TMP/rec.pid")" 2>/dev/null || true
# the recorder died without cleaning up and its number now belongs to another program
new_home
stale_prep() { python3 -c 'import signal, time; signal.signal(signal.SIGINT, signal.SIG_DFL); time.sleep(30)' & echo $! >"$1/monolith-gsr.pid"; echo $! >"$TMP/other.pid"; printf '1700000000000\t/x/v.mp4\n' >"$1/monolith-gsr.info"; }
RUN_PREP=stale_prep run_harness capture MONOLITH_TEST_STOP=always
[[ $(result recording) == false ]] && ok "a pid file whose number belongs to another program: not recording" || ko "a pid file whose number belongs to another program: not recording"
sleep 0.3
check "... and stopping does not interrupt that program" kill -0 "$(cat "$TMP/other.pid")"
kill "$(cat "$TMP/other.pid")" 2>/dev/null || true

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

echo "== bar modules: the default theme's refinement, the Nothing theme as it was"
new_home
run_harness barstyle
check "bar style (default): loads without QML errors" no_qml_errors
bexpect() { [[ $(result "$1") == "$2" ]] && ok "bar style ($3): $4" || ko "bar style ($3): $4 (got '$(result "$1")', want '$2')"; }
bexpect theme "default" default "the default theme is on"
bexpect plate "5/5/12/24" default "a capsule plate (radius = half its 24 px height) with 5 px on each side"
bexpect icon "15/5" default "module icons a step above the 13 px text, 5 px from their value"
bexpect weight "600" default "module text in SemiBold"
bexpect clock "14" default "the clock one step larger than the modules"
bexpect value "42|%" default "a value and its unit are drawn apart (the unit one tone dimmer)"
bexpect bare "7" default "a value without a unit is one text"
bexpect pad "horizontal/5" default "a horizontal bar's padding"
new_home
printf '{ "barPosition": "left" }\n' >"$STATE/settings.json"
run_harness barstyle
check "bar style (default, vertical): loads without QML errors" no_qml_errors
bexpect pad "vertical/4" "default, vertical" "a vertical bar keeps a tighter 4 px pad"
bexpect icon "17/5" "default, vertical" "17 px icons on a vertical bar"
new_home
mkdir -p "$HOME_DIR/.config/monolith"
printf '{ "defaults": { "enabled": true, "monochrome": true }, "palette": {} }\n' >"$HOME_DIR/.config/monolith/nothing.json"
printf '{ "nothingLookDone": true }\n' >"$STATE/settings.json"   # keep the bar on top (its first-run look is not under test)
run_harness barstyle
check "bar style (Nothing): loads without QML errors" no_qml_errors
bexpect theme "nothing" Nothing "the Nothing theme is on"
bexpect plate "3/3/4/22" Nothing "the plate as it was: 3 px sides, radius 4, 22 px tall"
bexpect icon "13/4" Nothing "13 px icons, 4 px from their value, as before"
bexpect weight "700" Nothing "module text in Bold, as before"
bexpect clock "13" Nothing "the clock size as before"
bexpect value "42%" Nothing "a value and its unit stay one string"
bexpect bare "7" Nothing "a value without a unit is one text"
new_home
mkdir -p "$HOME_DIR/.config/monolith"
printf '{ "defaults": { "enabled": true, "monochrome": true }, "palette": {} }\n' >"$HOME_DIR/.config/monolith/nothing.json"
printf '{ "nothingLookDone": true, "barPosition": "left" }\n' >"$STATE/settings.json"
run_harness barstyle
check "bar style (Nothing, vertical): loads without QML errors" no_qml_errors
bexpect pad "vertical/3" "Nothing, vertical" "a vertical bar's pad as before"
bexpect icon "17/4" "Nothing, vertical" "17 px icons on a vertical bar, as before"

echo "== bar modules: what they say and how they are grouped (tests/qml/barmodules.qml)"
if command -v gdbus >/dev/null 2>&1; then
    bmexpect() { [[ $(result "$1") == "$2" ]] && ok "bar modules ($bm): $3" || ko "bar modules ($bm): $3 (got '$(result "$1")', want '$2')"; }
    # Bar.qml is a layer-shell window (no offscreen backend), so its Zone component is taken out into a file of its own
    bm_zone() {
        { sed -n '/^import/p' "$SHELL_DIR/Bar.qml"
          awk '/^    component Zone: /{ on = 1; sub(/component Zone: /, "") } on{ print } on && /^    }$/{ exit }' "$SHELL_DIR/Bar.qml"; } >"$1/../shell/Zone.qml"
    }
    bm_set='"language": "en", "showSysmon": false, "shellAnimations": false, "clockSeconds": true, "clockDate": "", "notifHistoryMax": 200, "nothingLookDone": true'
    bm="default"
    new_home; printf '{ %s }\n' "$bm_set" >"$STATE/settings.json"
    RUN_PREP=bm_zone run_harness barmodules
    check "bar modules ($bm): loads without QML errors" no_qml_errors
    bmexpect theme "default/horizontal" "the theme and bar under test"
    bmexpect sysmon "CPU,60,°,GPU,45,°,RAM,36,% white:" "the readings have names, none stands out while cool"
    bmexpect warm "CPU,85,°" "from 80 degrees only the hot reading turns white"
    bmexpect hot "CPU,92,° bold:CPU,92,° alert:true" "from 90 degrees it is bold as well, with the alert plate"
    bmexpect nogpu "CPU,92,°,RAM,36,%" "a sleeping GPU takes no room"
    bmexpect still "true" "one digit or two: the unit stays where it was"
    bmexpect online " white:" "online is the icon alone"
    bmexpect nointernet "No internet white:icon,No internet" "no internet: icon and text in white"
    bmexpect offline "Disconnected white:icon,Disconnected" "disconnected: icon and text in white"
    bmexpect clock "00:00|:00 / 0:00:00 XM / 00.00:00 / 00:00:00 00/00 / 00:00" "the seconds apart only when a preset ends in them"
    bmexpect cover "true" "the cover's corners are masked"
    bmexpect zone1 "sysmon:0 network:4 volume:0 bell:4" "4 px more between groups"
    bmexpect zone2 "bell:0 volume:4 network:0 sysmon:4" "the first visible module gets none, in any order"
    bmexpect zone3 "sysmon:0 volume:4" "a hidden module is not a neighbour"
    bmexpect bell0 "" "no notifications: no count"
    bmexpect bell3 "3 pill:true" "the count sits in a pill"
    bmexpect quiet "" "do not disturb: the crossed bell alone"
    bmexpect bell100 "99+" "the pill stops at 99+"
    for bm in "Nothing" "default, vertical" "Nothing, vertical"; do
        [[ $bm == Nothing* ]] && nothing_home || new_home
        [[ $bm == *vertical ]] && pos=left || pos=top
        printf '{ %s, "barPosition": "%s" }\n' "$bm_set" "$pos" >"$STATE/settings.json"
        RUN_PREP=bm_zone run_harness barmodules
        check "bar modules ($bm): loads without QML errors" no_qml_errors
        bmexpect cover "false" "the cover as it was"
        bmexpect zone1 "sysmon:0 network:0 volume:0 bell:0" "no room between groups"
        bmexpect bell3 "3 pill:false" "the plain count"
        bmexpect bell100 "100" "the count is not cut"
        bmexpect quiet "3" "do not disturb keeps the count"
        [[ $bm == Nothing ]] || continue
        bmexpect sysmon "60°,45°,36% white:" "icons and values, no names"
        bmexpect online "Connected white:" "online is written"
        bmexpect offline "Disconnected white:" "disconnected in the usual tone"
        bmexpect clock "00:00:00 / 0:00:00 XM / 00.00:00 / 00:00:00 00/00 / 00:00" "the clock is one text"
    done
else
    echo "  skip  gdbus not installed"
fi

echo "== stats menu: one block per metric, the chart scaled to its peak and aligned right"
new_home
STUB_MENU=1 run_harness stats
check "stats menu: loads without QML errors" no_qml_errors
sexpect() { [[ $(result "$1") == "$2" ]] && ok "stats menu ($3): $4" || ko "stats menu ($3): $4 (got '$(result "$1")', want '$2')"; }
sexpect theme "default" default "the default theme is on"
sexpect top "25/50/100/25/25/50" default "the chart's top is the smallest of 25 / 50 / 100 that holds the peak"
sexpect peak "pico 14%|pico -" default "the footer's peak (PT-BR), a dash with no samples"
sexpect count "3/0/1/40" default "one point per visible sample, at most 40"
sexpect finite "true" default "no NaN with 0 or 1 sample"
sexpect right "true" default "fewer than 40 samples end at the right edge, one step apart (not stretched)"
sexpect full "true/pico 44%" default "40 samples span the whole width; the peak counts the visible ones only"
sexpect y "15.3/3/34" default "14 % on a 25 % scale sits mid-chart; 100 % touches the top inset of a 34 px chart"
sexpect pct "3|-" default "the percentage, a dash when unavailable"
sexpect width "true" default "the percentage keeps one width whatever its value"
sexpect detail "43°C||11.2 / 31.2 G" default "the temperature (omitted when unavailable), RAM's used / total"
sexpect graph "false/false/true/false" default "no line under 2 samples; the dot on 1 sample, none on 0"
sexpect temp "mid/white/white+chip" default "temperature: grey, white from 80 °C, white on a critical plate from 90 °C"
sexpect bold "true" default "the 90 °C temperature in bold"
sexpect wiring "-/false/1.5 / 8.0 G/19|true/false/70°C|true/12" default "the menu's blocks follow Stats: CPU '-', no GPU block without load or temperature, RAM used / total; GPU temperature only: no chart; GPU load: chart"
new_home
printf '{ "language": "en" }\n' >"$STATE/settings.json"
STUB_MENU=1 run_harness stats
sexpect peak "peak 14%|peak -" English "the footer's peak in English"
new_home
mkdir -p "$HOME_DIR/.config/monolith"
printf '{ "defaults": { "enabled": true, "monochrome": true }, "palette": {} }\n' >"$HOME_DIR/.config/monolith/nothing.json"
printf '{ "nothingLookDone": true }\n' >"$STATE/settings.json"
STUB_MENU=1 run_harness stats
check "stats menu (Nothing): loads without QML errors" no_qml_errors
sexpect theme "nothing" Nothing "the Nothing theme is on"
sexpect temp "mid/white/alert" Nothing "temperature: grey, white from 80 °C, the alert colour from 90 °C (no plate)"
sexpect finite "true" Nothing "no NaN"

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
trexpect names "Steam|Claude|Claude|my_app|_status_icon_1" default "the app's name: its title, its tooltip, or the id without Chromium's _status_icon_N"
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

echo "== media position: a player whose clock runs past the track (YouTube Music on pause, play and seek)"
if python3 -c 'import gi; gi.require_version("Gio", "2.0")' 2>/dev/null; then
    mexpect() { [[ $(result "$1") == ok ]] && ok "media position ($2): $3" || ko "media position ($2): $3 (got '$(result "$1")')"; }
    # the runs are mostly waiting for the clocks, so they go at the same time, each in its own folder and session bus
    mrun() {   # <scene> <seconds between the app's two clocks>
        TMP="$TMP/media-$1-$2"; mkdir -p "$TMP"; new_home
        RUN_TIMEOUT=40 run_harness media MONOLITH_TEST_MPRIS="$ROOT/tests/fake-mpris.py" MONOLITH_TEST_SCENE="$1" MONOLITH_TEST_BASE="$2"
        cp "$LOG" "$TMP.log"
    }
    # 549: the position goes past the length; 40: wrong but possible (the second track of a session); 0: a sane player
    MPIDS=()
    for base in 549 40 0; do for scene in one two; do mrun "$scene" "$base" & MPIDS+=($!); done; done
    for scene in late wrong; do mrun "$scene" 549 & MPIDS+=($!); done
    mrun other 0 & MPIDS+=($!)
    for base in 549 0; do for scene in skip stall; do mrun "$scene" "$base" & MPIDS+=($!); done; done
    wait "${MPIDS[@]}"
    for base in 549 40 0; do
        LOG="$TMP/media-one-$base.log"
        check "media position (+$base s): loads without QML errors" no_qml_errors
        mexpect playing "+$base s" "right while it plays"
        mexpect exactPlaying "+$base s" "to the second, though the app only gives whole ones"
        mexpect exactTick "+$base s" "the second changes with the app's, not up to a second later"
        mexpect paused "+$base s" "pausing keeps the position"
        mexpect exactPaused "+$base s" "pausing does not lose the fraction of a second"
        mexpect exactResumed "+$base s" "playing again does not lose it either"
        mexpect seekPaused "+$base s" "a seek from the shell while paused"
        mexpect resumed "+$base s" "playing again goes on from there"
        mexpect resumedLater "+$base s" "and stays right"
        mexpect seekPlaying "+$base s" "a seek from the shell while playing"
        mexpect appSeek "+$base s" "a seek made in the app"
        mexpect nextTrack "+$base s" "the next track starts at 0"
        LOG="$TMP/media-two-$base.log"
        mexpect music "+$base s" "right while it plays, with another player open"
        mexpect otherPlaying "+$base s" "another player takes over"
        mexpect otherSeek "+$base s" "a seek in a well-behaved player is believed"
        mexpect otherPaused "+$base s" "a well-behaved player pauses"
        mexpect back "+$base s" "back to the paused music"
        mexpect backPlays "+$base s" "play, pause and play at once: right to the second"
    done
    for base in 549 0; do
        LOG="$TMP/media-skip-$base.log"
        mexpect skipFast "+$base s" "a skip the app tells late: right about a second after it does"
        mexpect skipLate "+$base s" "and it stays right"
        mexpect skipWaits "+$base s" "a skip to a track that is still loading waits at 0:00"
        mexpect skipLoaded "+$base s" "and follows the sound once it starts"
        mexpect skipTitle "+$base s" "three skips in a row: the last track"
        mexpect skipMany "+$base s" "three skips in a row: its time"
        LOG="$TMP/media-stall-$base.log"
        mexpect stall "+$base s" "the sound stops to load in the middle: the time is put right"
        mexpect repeat "+$base s" "a track on repeat starts over, though no signal tells it"
    done
    LOG="$TMP/media-wrong-549.log"
    mexpect wrong "wrong length" "a position that cannot be measured is tried less and less often"
    LOG="$TMP/media-other-0.log"
    mexpect otherPast "another player" "past the end: the length is the limit"
    mexpect otherFree "another player" "right again: no longer checked"
    mexpect otherAfter "another player" "right again: its own clock"
    LOG="$TMP/media-late-549.log"
    mexpect latePaused "shell started on a paused track" "never past the length"
    mexpect lateHealed "shell started on a paused track" "right soon after it plays"
else echo "  skip  media position: python3-gobject is needed"; fi

echo "== network / Bluetooth management (Settings pages, nmcli parsers, device types) and the polkit dialog's skins"
new_home
# fake nmcli: every call is logged in $NMLOG (the editor with what it read on stdin); `up` fails for bad-uuid
NMBIN="$TMP/nmbin"; NMLOG="$TMP/nmlog"; mkdir -p "$NMBIN"; : >"$NMLOG"
cat >"$NMBIN/nmcli" <<'SH'
#!/usr/bin/env bash
args="$*"
case $args in
    *"connection edit uuid "*) printf 'edit %s <%s>\n' "${args##* }" "$(tr '\n' '|')" >>"$NMLOG" ;;
    *"802-11-wireless-security.psk connection show uuid slow-uuid") echo "show $args" >>"$NMLOG"; sleep 0.3; echo 'late:secret' ;;
    *"802-11-wireless-security.psk connection show uuid locked-uuid") echo "Error: not authorized" >&2; exit 1 ;;
    *"802-11-wireless-security.psk connection show uuid "*) echo "show $args" >>"$NMLOG"; echo 'old pass\1' ;;
    *"connection up uuid bad-uuid") echo "up bad-uuid" >>"$NMLOG"; echo "Error: Connection activation failed: Secrets were required, but not provided" >&2; exit 4 ;;
    *"connection up uuid "*) echo "up ${args##* }" >>"$NMLOG" ;;
    *) echo "other $args" >>"$NMLOG" ;;
esac
SH
printf '#!/bin/sh\nexit 7\n' >"$NMBIN/curl"                 # Settings > Update asks GitHub: no network here
chmod +x "$NMBIN"/*
run_harness ui PATH="$NMBIN:$PATH" NMLOG="$NMLOG"
check "ui: loads without QML errors" no_qml_errors
uexpect() { [[ $(result "$1") == "$2" ]] && ok "ui: $3" || ko "ui: $3 (got '$(result "$1")', want '$2')"; }
uexpect pages "true/true" "Settings > Network and Settings > Bluetooth are built"
uexpect profiles "3 Casa: 5G|11111111-aaaa|true|10|true|wpa-psk ; Cafe|33333333-cccc|false|-5|false|- ; @weird|44444444-dddd|false|0|false|-" "saved Wi-Fi profiles: escaped colons, auto-connect, priority, active, key management, a name starting with @; wired profiles left out"
uexpect details "AA:BB:CC:DD:EE:FF|Casa: 5G|36|5180 MHz|540 Mbit/s|78|WPA2 WPA3" "the current link's radio details come from the line in use"
uexpect detailsNone "{}" "no line in use: no details"
uexpect pskValid "10000011" "a Wi-Fi password: 8 to 63 characters without spaces at the ends or line breaks, or 64 hex digits"
check "ui: a saved network's new password is written in place, through the editor's stdin" grep -qxF 'edit ok-uuid <set 802-11-wireless-security.psk new pass:1\x|save persistent|quit|>' "$NMLOG"
check "ui: ... then the network is brought up with it" grep -qx 'up ok-uuid' "$NMLOG"
[[ $(grep bad-uuid "$NMLOG" | tail -n 1) == 'edit bad-uuid <set 802-11-wireless-security.psk old pass\1|save persistent|quit|>' ]] &&
    ok "ui: a refused new password: the old one is put back" || ko "ui: a refused new password: the old one is put back ($(grep bad-uuid "$NMLOG" | tr '\n' ';'))"
check "ui: the old password cannot be read (polkit refused): the new one is not written over it" bash -c "! grep -q 'edit locked-uuid' '$NMLOG'"
uexpect pskLocked "said/free" "... and the menu says the change did not happen"
check "ui: changing a password never deletes the profile" bash -c "! grep -q delete '$NMLOG'"
check "ui: saved passwords are read unescaped" grep -q -- '-s --escape no -g 802-11-wireless-security.psk connection show uuid slow-uuid' "$NMLOG"
uexpect pskStale '""/' "a saved password that arrives after it was hidden stays hidden"
uexpect pins "123456|abremove0011|0123456789abcdef" "a pairing PIN / passkey reaches the agent as one line of letters and digits (no second command)"
uexpect kinds "Headphones,Headphones,Speaker,Keyboard,Mouse,Gamepad,Phone,Computer,Camera,Printer,Other" "BlueZ icon names map to device types"
uexpect sig_good "allowed/calm/This update is signed" "Settings > Update: a signed update says so"
uexpect sig_unsigned "refused/warns/This update is not signed" "... one without a signature warns and has no button"
uexpect sig_untrusted "refused/warns/The signature of this update is not valid" "... one signed with another key as well"
uexpect sig_silent "refused/warns/The signature could not be checked" "... a check that answered nothing is not a pass"
uexpect sig_off "allowed/calm/Signatures are not checked here" "... a copy without keys says that nothing is checked"
uexpect sig_goodNow "allowed/calm/The latest version is signed" "... with nothing to install it speaks of the latest version"
uexpect sig_unsignedNow "refused/calm/The latest version is not signed" "... and does not raise an alarm over a version that is already there"
uexpect sig_detached "allowed/calm/This copy is not on a branch" "... a clone outside a branch is not blamed on the repository"
uexpect sig_unknown "refused/warns/This update is not signed" "... how far behind is unknown: never said to be nothing to install"
uexpect sigTexts_en "12/12/false" "... every state has its own title and explanation in English"
uexpect sigTexts_pt "12/12/false" "... and in Portuguese"
uexpect sigFacts "me,SHA256:abc,0123456" "... who signed, with which key, which version"
uexpect sigExplainNix "upSigWhat1,upSigWhatNix,upSigWhat4/true" "... on NixOS, where nothing is checked, it does not promise that a wrong signature stops the update"
uexpect sigHint true "... without ssh-keygen it says which package to install"
uexpect skins "true/true" "both skins of the authentication dialog load"
uexpect exited "1/1" "each skin reports once that its exit animation ended"
uexpect authUp "true/true" "the authentication window comes up with a request waiting for a response"
uexpect authPrompt "true/Verification code" "PAM's standard password prompt is shown in the shell's language, any other prompt as it came"
uexpect authEnded "false/false/true" "a request that ends while the dialog is up (caller gone) keeps its last message, reads nothing from the null flow"

echo "== keyboard layout and variant (tests/qml/keyboard.qml)"
new_home
kstubs="$TMP/kb-stubs"; mkdir -p "$kstubs"
cat >"$kstubs/xkbcli" <<'SH'
#!/bin/sh
case "$3/$5" in us/ | br/ | de/ | ie/ | "us(intl)/" | us/intl | us/altgr-intl | br/abnt2 | ie/CloGaelach) ;; *) exit 1 ;; esac
SH
printf '#!/bin/sh\necho ok\n' >"$kstubs/hyprctl"
chmod +x "$kstubs"/*
printf '{ "language": "en", "overrides": { "kbLayout": "br", "kbVariant": "intl" } }\n' >"$STATE/settings.json"      # saved by an older version
run_harness keyboard PATH="$kstubs:$PATH"
check "keyboard: loads without QML errors" no_qml_errors
# <in use>|<shown in the fields>|<reason>
kbexpect() { [[ $(result "$1") == "$2" ]] && ok "keyboard: $3" || ko "keyboard: $3 (got '$(result "$1")', want '$2')"; }
nolayout="No such layout. The previous one is still in use."
novariant() { echo "No such variant for $1. Using the default."; }
kbexpect field input/keyboard "Settings > Input has a variant field"
kbexpect found true "a search for intl finds it"
kbexpect startup "br/|br/intl|$(novariant br)|{\"kbLayout\":\"br\",\"kbVariant\":\"\"}" "a wrong pair already saved is noticed at the start: no variant is used, the field says why"
kbexpect set "us/intl|us/intl|" "a variant is set, without the spaces around it"
kbexpect clear "us/|us/|" "an empty field takes the variant away"
kbexpect mixedCase "ie/CloGaelach|ie/CloGaelach|" "a variant's name may have capitals"
kbexpect otherLayout "br/|br/|" "another layout does not inherit the variant (br has no intl)"
kbexpect sameLayout "us/intl|us/intl|" "the same layout again keeps it"
kbexpect addLayout "us,br/intl|us,br/intl|" "a layout added after it keeps it"
kbexpect secondLayout "de,br/,abnt2|de,br/,abnt2|" "each layout of a list has its own variant"
kbexpect inLayout "us(intl)/|us(intl)/|" "a variant written in the layout, us(intl), replaces the field's"
kbexpect overLayout "us,br/altgr-intl|us,br/altgr-intl|" "... and the field replaces the one written in the layout"
kbexpect clearInLayout "us(intl)/|us(intl)/|" "an empty field leaves us(intl) as it is"
kbexpect noVariant "br/|br/intl|$(novariant br)" "a variant the layout does not have: the default runs, the field keeps the text and says why"
kbexpect twice "br/abnt2|br/abnt2|" "typed again before the answer: the last one is the one used"
kbexpect reset "true/" "Reset changes clears a refused variant"
kbexpect noVariantAfter "br/|br/nope|$(novariant br)" "... also when a good one was in use"
kbexpect halfVariant "us,br/intl,|us,br/intl,nope|$(novariant br)" "in a list only the wrong one is left out"
kbexpect garbage "us/|us/x\" })|$(novariant us)" "text that cannot be a variant is refused the same way"
kbexpect corrected "br/abnt2|br/abnt2|" "a right variant clears the reason"
kbexpect noLayout "us/intl|xx/intl|$nolayout" "a layout that does not exist changes nothing"
kbexpect garbageLayout "us/intl|../us/intl|$nolayout" "... nor text that cannot be a layout"
kbexpect saved us/intl "both are saved together"
gen="$HOME_DIR/.config/hypr/generated/settings.lua"
grep -q 'kb_layout = "us"' "$gen" 2>/dev/null && grep -q 'kb_variant = "intl"' "$gen" &&
    ok "keyboard: generated/settings.lua has both" || ko "keyboard: generated/settings.lua has both"
new_home
mkdir -p "$TMP/nokb"; for t in sh bash cat mkdir timeout env sed grep dbus-run-session dbus-daemon hyprctl; do ln -sf "$(command -v "$t")" "$TMP/nokb/$t"; done
run_harness keyboard PATH="$TMP/nokb"
kbexpect noVariant "br/intl|br/intl|" "without xkbcli the pair is used as it is"

echo "== the folder chooser of Settings (tests/qml/picker.qml)"
new_home
pstubs="$TMP/picker-stubs"; mkdir -p "$pstubs" "$TMP/my walls"
cat >"$pstubs/zenity" <<'SH'
#!/bin/sh
# the first folder asked for is answered, the second one is cancelled
printf '%s\n' "$@" >>"$HOME/args"; echo -- >>"$HOME/args"
[ "$(grep -cx -- -- "$HOME/args")" = 1 ] || exit 1
printf '%s\n' "$PICKER_ANSWER"
SH
chmod +x "$pstubs/zenity"
run_harness picker PATH="$pstubs:$PATH" PICKER_ANSWER="$TMP/my walls"
check "picker: loads without QML errors" no_qml_errors
pexpect() { [[ $(result "$1") == "$2" ]] && ok "picker: $3" || ko "picker: $3 (got '$(result "$1")', want '$2')"; }
pexpect buttons "true/false" "a folder field has the Choose button, another text field does not"
pexpect picked "$TMP/my walls" "the folder chosen is saved (with a space in its name)"
pexpect cancelled "$TMP/my walls/" "cancelling keeps the folder and shows no error"
check "picker: it asks for a folder" grep -qx -- --directory "$HOME_DIR/args"
check "picker: it opens at the folder in use" grep -qxF -- "--filename=$TMP/my walls/" "$HOME_DIR/args"
new_home
# every program but the choosers
nochooser="$TMP/no-chooser"; mkdir -p "$nochooser"
for d in ${PATH//:/ }; do for f in "$d"/*; do case ${f##*/} in zenity | kdialog | yad) ;; *) [[ -x $f && ! -e $nochooser/${f##*/} ]] && ln -s "$f" "$nochooser/"; esac; done; done 2>/dev/null
run_harness picker PATH="$nochooser" MONOLITH_TEST=none
pexpect none true "without a file chooser it says so and changes nothing"

echo "== programs that fail or hang (tests/qml/audit.qml)"
new_home
astubs="$TMP/audit-stubs"; mkdir -p "$astubs"
cat >"$astubs/hyprctl" <<'SH'
#!/bin/sh
w=$(printf '%s' "$*" | grep -o 'mode = "[0-9]*' | grep -o '[0-9]*$')
[ -n "$w" ] && echo "$w" >>"$HOME/evals"
case "$*" in
    *9999x*) echo "error: invalid mode" ;;
    *eval*) sleep 0.1; [ -n "$w" ] && echo "$w" >"$HOME/mode"; echo ok ;;
    *monitors*) printf '[{ "name": "T-1", "width": %s, "height": 1080, "refreshRate": 60, "scale": 1, "transform": 0, "x": 0, "y": 0, "disabled": false, "availableModes": [] }]\n' "$(cat "$HOME/mode" 2>/dev/null || echo 1920)" ;;
esac
SH
printf '#!/bin/sh\nexec sleep 30\n' >"$astubs/grim"
printf '#!/bin/sh\nexit 126\n' >"$astubs/pkexec"
chmod +x "$astubs"/*
run_harness audit PATH="$astubs:$PATH" MONOLITH_NO_FX=1
chmod 700 "$HOME_DIR/.config/hypr/generated" 2>/dev/null
check "audit: loads without QML errors" no_qml_errors
aexpect() { [[ $(result "$1") == "$2" ]] && ok "audit: $3" || ko "audit: $3 (got '$(result "$1")', want '$2')"; }
aexpect refused "false/1920/0/true" "a monitor layout Hyprland refuses goes back by itself and says why"
aexpect keptTooSoon "false/1920/true" "Keep pressed before Hyprland answered: a refused layout is not kept"
aexpect file_none absent "... nor saved"
aexpect accepted "true/1280/" "a layout it accepts waits for Keep"
aexpect kept "false/" "Keep ends the countdown"
aexpect file_kept 'mode = "1280x1080' "... and saves it"
aexpect reverted "false/1280" "Revert pressed before the answer goes back"
[[ $(grep -A1 1600 "$HOME_DIR/evals" 2>/dev/null | tail -n 1) == 1280 ]] && ok "audit: ... in Hyprland as well (sent after the first command)" || ko "audit: ... in Hyprland as well ($(tr '\n' ' ' <"$HOME_DIR/evals"))"
aexpect notWritten true "a layout that cannot be saved says so"
aexpect grim "false/A captura falhou" "a grim that hangs is given up, and the next capture is possible"
aexpect limit "Limite de carga não alterado" "a cancelled password dialog says the charge limit did not change"
aexpect detect true/true "the noise engines found are used"
aexpect detectFailed false/true "a check that fails does not switch the microphone effects off"
aexpect detectCut false/true "... nor one that was cut short"
aexpect detectGone true/false "an engine that was removed does"
aexpect lockMedia profile/true "Settings > Profile can hide the music on the lock screen (shown by default)"
aexpect lockNotifs profile/true "Settings > Profile can hide the notifications on the lock screen (shown by default)"
check "audit: the lock screen follows it" grep -q 'PanelMedia {.*visible: Settings.lockMedia;' "$SHELL_DIR/lock/LockPanel.qml"
check "audit: hypridle never switches the computer off" bash -c '! grep -q poweroff "$1"' _ "$ROOT/configs/.config/hypr/hypridle.conf"

echo "== a Wi-Fi password while the list changes (tests/qml/wifi.qml)"
new_home
STUB_MENU=1 run_harness wifi
check "wifi: loads without QML errors" no_qml_errors
[[ $(result page) == "half typ/true/true" ]] && ok "wifi: Settings keeps what was typed, and the list follows the scan" || ko "wifi: Settings keeps what was typed (got '$(result page)')"
[[ $(result menu) == "half typ/true/true" ]] && ok "wifi: the bar's menu as well" || ko "wifi: the bar's menu as well (got '$(result menu)')"

echo "== text from outside, Bluetooth prompts, event streams (tests/qml/safety.qml)"
new_home
run_harness safety MONOLITH_BT_AGENT=0
check "safety: loads without QML errors" no_qml_errors
safe_expect() { [[ $(result "$1") == "$2" ]] && ok "safety: $3" || ko "safety: $3 (got '$(result "$1")', want '$2')"; }
safe_expect txt true "Txt shows text as it is (a title with <img src=http...> is not markup and fetches nothing)"
safe_expect barTxt true "BarTxt as well"
safe_expect body '<b>Hi</b> you<br>1 &lt; 2 &amp; <i>it</i> s <u>u</u>' "a notification's body keeps b, i, u, br and links, loses pictures and the rest"
safe_expect links '<a href="https://a.b/c?d=1&amp;e">web</a> file</a> <a href="http://q">q</a>' "only http(s) links stay links"
safe_expect tricks '&lt;im<b>g src="http://t/x">|&lt;<b>img src="http://t/x">||&lt;a href="https://x" onclick="">z</a>|&lt;img src="http://t/x"' "nested or unfinished tags cannot rebuild a picture"
safe_expect empty '["",""]' "no body: no text"
safe_expect openable "true,true,true,false,false,false,false,false,false" "a click on a notification's link opens web pages only"
safe_expect btAuthorize "authorize/" "an incoming pairing is asked for even while this computer pairs another device, and names no device"
safe_expect btConfirmOurs "confirm/My headset" "the code of the pairing started here names its device"
safe_expect btConfirmOther "confirm/" "a code that comes while only connecting does not borrow that device's name"
safe_expect btAuthorizePaired "authorize/" "an incoming pairing is asked for while connecting a paired device"
safe_expect btService "true,true,false,false,false" "a service is allowed by itself only when the device connected here is the only one that could ask"
safe_expect btSpoof none "a device's name cannot raise a prompt"
safe_expect btSpoofCancel display "... nor cancel one"
safe_expect esRetried true "an event command that dies is started again"
safe_expect esPauses "5000,10000,20000,40000,60000,60000" "... after a pause that grows with each failure in a row, up to a minute"
safe_expect esCalm 5000 "... and is short again once it ran for a while"
safe_expect esBack true "... and stays up once it works"
safe_expect esStopped true "... and stops when no longer wanted"
safe_expect esLongStopped true "a command that never died stops as well"
safe_expect esWantedAgain true "wanted again: it runs again"
safe_expect esDead false "a command that died waits for its pause"
safe_expect esAskedAgain true "... but not when it is asked for again"
# every text element says how it reads its text: without textFormat, Qt guesses, and a title can be HTML
raw=$(python3 - "$SHELL_DIR" "$ROOT/greeter" <<'PY'
import pathlib, re, sys
for base in sys.argv[1:]:
    for f in sorted(pathlib.Path(base).rglob("*.qml")):
        s = f.read_text()
        for m in re.finditer(r"(?<![\w.])Text\s*\{", s):
            depth, i = 1, m.end()
            own = ""
            while i < len(s) and depth:
                c = s[i]
                depth += (c == "{") - (c == "}")
                if depth == 1: own += c
                i += 1
            if "textFormat:" not in own: print(f"{f.name}:{s.count(chr(10), 0, m.start()) + 1}", end=" ")
PY
)
[[ -z $raw ]] && ok "safety: every raw Text element sets its textFormat" || ko "safety: every raw Text element sets its textFormat ($raw)"
styled=$(grep -rho 'Text.StyledText' "$SHELL_DIR/menus" | wc -l); safe=$(grep -rho 'Notifs.safeBody(' "$SHELL_DIR/menus" | wc -l)
(( styled > 0 && styled == safe )) && ok "safety: every styled text of the menus goes through safeBody" || ko "safety: every styled text of the menus goes through safeBody ($styled styled, $safe filtered)"

echo
printf 'passed: %s   failed: %s\n' "$PASS" "$FAIL"
(( FAIL == 0 ))
