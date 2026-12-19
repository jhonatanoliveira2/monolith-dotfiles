#!/usr/bin/env bash
# test-scripts.sh - the shell's helper scripts (configs/.config/quickshell/scripts) against throw-away fixtures:
# a fake `curl` that records every URL and answers from canned files (no network), a local git remote, an empty
# HOME. Nothing of the real system is read or changed, and no quickshell is needed (this runs in CI).
# Usage: bash tests/test-scripts.sh
set -uo pipefail
export LC_ALL=C.UTF-8

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/configs/.config/quickshell/scripts"
PASS=0 FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
ok() { PASS=$(( PASS + 1 )); printf '  ok    %s\n' "$1"; }
ko() { FAIL=$(( FAIL + 1 )); printf '  FAIL  %s\n' "$1"; }
check() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else ko "$d"; fi; }
is() { if [[ $2 == "$3" ]]; then ok "$1"; else ko "$1 (got: ${2:0:80})"; fi; } # is <description> <actual> <expected>

for t in jq git; do command -v "$t" >/dev/null 2>&1 || { echo "skip: $t is needed"; exit 0; }; done

# --- fake curl: logs the URL (the argument that starts with http) and prints $FAKE/<host> when it exists --------
FAKE="$TMP/fake"; BIN="$TMP/bin"
mkdir -p "$FAKE" "$BIN"
cat >"$BIN/curl" <<'SH'
#!/usr/bin/env bash
url=""
for a; do case $a in http://* | https://*) url=$a ;; esac; done
host=${url#*://}; host=${host%%/*}
echo "$host" >>"$FAKE/requests"
[[ -f $FAKE/$host ]] && { cat "$FAKE/$host"; exit 0; }
exit 22
SH
chmod +x "$BIN/curl"
requests() { sort -u "$FAKE/requests" 2>/dev/null | tr '\n' ' '; }
fresh() { rm -f "${FAKE:?}"/*; export XDG_CACHE_HOME="$TMP/cache-$RANDOM" HOME="$TMP/home"; mkdir -p "$HOME"; }
run() { FAKE="$FAKE" PATH="$BIN:$PATH" bash "$@"; }

echo "== lyrics.sh"
fresh
printf '{ "syncedLyrics": "[00:01.00]hello", "plainLyrics": "hello" }' >"$FAKE/lrclib.net"
out=$(run "$S/lyrics.sh" "Artist" "Title" "Album" 200)
is "synced lyrics from LRCLIB" "$(head -n 1 <<<"$out")" $'lrclib\tsynced'
is "only LRCLIB was asked (the first source answered)" "$(requests)" "lrclib.net "
check "the result is cached" test -s "$XDG_CACHE_HOME/quickshell-monolith/lyrics/Artist - Title.lrc"
rm -f "$FAKE/requests"
run "$S/lyrics.sh" "Artist" "Title" "Album" 200 >/dev/null
is "a cached song makes no request" "$(requests)" ""

fresh
out=$(run "$S/lyrics.sh" "Artist" "Title" "" 0)
is "no source has it: none" "$out" "none"
is "every source was asked" "$(requests)" "api.lyrics.ovh lrclib.net music.163.com "
check "a miss with every source is cached" test -s "$XDG_CACHE_HOME/quickshell-monolith/lyrics/Artist - Title.lrc"

fresh
out=$(run "$S/lyrics.sh" "Artist" "Title" "" 0 "lrclib")
is "sources = lrclib: nothing is sent to the others" "$(requests)" "lrclib.net "
check "a miss with a limited list is not cached" test ! -e "$XDG_CACHE_HOME/quickshell-monolith/lyrics/Artist - Title.lrc"
fresh
run "$S/lyrics.sh" "Artist" "Title" "" 0 "ovh" >/dev/null
is "sources = ovh: only lyrics.ovh" "$(requests)" "api.lyrics.ovh "

fresh
printf '{ "syncedLyrics": "[00:01.00]x" }' >"$FAKE/lrclib.net"
long=$(printf '歌%.0s' {1..150})                       # 150 characters, 450 bytes: over the 255-byte name limit
out=$(run "$S/lyrics.sh" "歌手" "$long" "" 0)
is "a very long multibyte title still returns lyrics" "$(head -n 1 <<<"$out")" $'lrclib\tsynced'
n=$(find "$XDG_CACHE_HOME/quickshell-monolith/lyrics" -name '*.lrc' | wc -l)
is "and is cached under a name that fits" "$n" "1"
fresh
printf '{ "syncedLyrics": "[00:01.00]x" }' >"$FAKE/lrclib.net"
run "$S/lyrics.sh" "AC/DC" "../../escape" "" 0 >/dev/null
is "slashes in the names stay inside the cache folder" "$(find "$TMP" -name '*.lrc' -not -path '*/quickshell-monolith/lyrics/*' | wc -l)$(find "$XDG_CACHE_HOME/quickshell-monolith/lyrics" -mindepth 2 | wc -l)" "00"

echo "== weather.sh"
fresh
run "$S/weather.sh" "" "" "" "" en 0 >/dev/null 2>&1
is "no city and locating by IP off: exit 3" "$?" "3"
is "and nothing was requested" "$(requests)" ""
fresh
printf '{ "city": "Testville", "loc": "10.5,-20.25" }' >"$FAKE/ipinfo.io"
printf '{ "current": {} }' >"$FAKE/api.open-meteo.com"
out=$(run "$S/weather.sh" "" "" "" "" en 1 2>/dev/null)
is "located by IP when allowed" "$(head -n 1 <<<"$out")" $'Testville\t10.5\t-20.25'
fresh
printf '{ "results": [ { "name": "Lisboa", "latitude": 38.7, "longitude": -9.1 } ] }' >"$FAKE/geocoding-api.open-meteo.com"
printf '{ "current": {} }' >"$FAKE/api.open-meteo.com"
out=$(run "$S/weather.sh" "Lisboa" "" "" "" pt 0 2>/dev/null)
is "a city is geocoded" "$(head -n 1 <<<"$out")" $'Lisboa\t38.7\t-9.1'
grep -q ipinfo "$FAKE/requests" && ko "a city never asks ipinfo.io" || ok "a city never asks ipinfo.io"
is "three lines: place, forecast, air quality ({} when unavailable)" "$(wc -l <<<"$out")" "3"

echo "== update-check.sh"
fresh
G() { git -c user.name=t -c user.email=t@t -c init.defaultBranch=main -c commit.gpgsign=false "$@"; }
G init -q "$TMP/origin"
mkdir -p "$TMP/origin/scripts"
echo 1 >"$TMP/origin/file"; echo 1 >"$TMP/origin/scripts/install.sh"
G -C "$TMP/origin" add -A; G -C "$TMP/origin" commit -qm "first"
G clone -q "$TMP/origin" "$TMP/clone"
out=$(run "$S/update-check.sh" "$TMP/clone" "")
is "up to date: behind=0" "$(sed -n 's/^behind=//p' <<<"$out")" "0"
is "up to date: no change listed" "$(grep -c '^change=' <<<"$out")" "0"
echo 2 >"$TMP/origin/file"; G -C "$TMP/origin" commit -qam "second: a file"
echo 2 >"$TMP/origin/scripts/install.sh"; G -C "$TMP/origin" commit -qam "third: the installer"
out=$(run "$S/update-check.sh" "$TMP/clone" "")
is "behind=2 after two new commits" "$(sed -n 's/^behind=//p' <<<"$out")" "2"
is "both commits are listed" "$(grep -c '^change=' <<<"$out")" "2"
grep -q '^change=[0-9a-f]* [0-9-]* third: the installer$' <<<"$out" && ok "a change line is: hash date subject" || ko "a change line is: hash date subject"
is "the target is the remote head" "$(sed -n 's/^target=//p' <<<"$out")" "$(G -C "$TMP/origin" rev-parse HEAD)"
is "installer=1: one file under scripts/ changes" "$(sed -n 's/^installer=//p' <<<"$out")" "1"
out=$(run "$S/update-check.sh" "$TMP/nowhere" "https://github.com/owner/repo" 2>/dev/null)
is "no clone: clone=0" "$(sed -n 's/^clone=//p' <<<"$out")" "0"
is "no clone: the repository is taken from the fallback URL" "$(sed -n 's/^slug=//p' <<<"$out")" "owner/repo"
is "no temporary file is left behind" "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'tmp.*' -newer "$TMP/origin/file" -user "$(id -u)" -type f 2>/dev/null | wc -l)" "0"

echo "== perf-stream.sh / sysmon-stream.sh"
out=$(timeout 4 bash "$S/perf-stream.sh" 1 2>&1 | head -n 6)
is "one block: net, cpu, mem, gpu, self, end" "$(cut -f1 <<<"$out" | tr '\n' ' ')" "net cpu mem gpu self end "
# a process whose name tries to be evaluated as an array subscript
cat >"$TMP/evil.c" <<'C'
#include <sys/prctl.h>
#include <unistd.h>
int main(void) { prctl(PR_SET_NAME, "a]$(touch X)", 0, 0, 0); sleep(4); return 0; }
C
if command -v cc >/dev/null 2>&1 && cc -o "$TMP/evil" "$TMP/evil.c" 2>/dev/null; then
    ( cd "$TMP" && ./evil & )
    sleep 0.3
    err=$( cd "$TMP" && timeout 3 bash "$S/perf-stream.sh" 1 2>&1 >/dev/null | head -n 3 )
    [[ ! -e $TMP/X && -z $err ]] && ok "a hostile process name is neither evaluated nor an error" || ko "a hostile process name is neither evaluated nor an error ($err)"
else
    echo "  skip  no C compiler for the process-name test"
fi
check "sysmon-stream.sh --probe" bash "$S/sysmon-stream.sh" --probe
line=$(timeout 3 bash "$S/sysmon-stream.sh" 1 | head -n 1)
[[ $line =~ ^cpu=-?[0-9]+\ cputemp=-?[0-9]+\ gpu=-?[0-9]+\ gputemp=-?[0-9]+\ ram=[0-9]+\ ramused=[0-9.]+\ ramtotal=[0-9.]+$ ]] && ok "sysmon line format" || ko "sysmon line format ($line)"

echo "== cleanup.sh"
fresh
mkdir -p "$XDG_CACHE_HOME/thumbnails/large" "$XDG_CACHE_HOME/pip"
head -c 2048 /dev/zero >"$XDG_CACHE_HOME/thumbnails/large/a.png"
export XDG_DATA_HOME="$TMP/data-$RANDOM"
out=$(PATH="$BIN:$PATH" bash "$S/cleanup.sh" scan 2>/dev/null)
grep -q "^thumbs|[0-9]*|1|$XDG_CACHE_HOME/thumbnails$" <<<"$out" && ok "scan lists the thumbnails with size and count" || ko "scan lists the thumbnails with size and count"
check "scan removes nothing" test -s "$XDG_CACHE_HOME/thumbnails/large/a.png"
bash "$S/cleanup.sh" run thumbs
check "run thumbs empties the folder" test ! -e "$XDG_CACHE_HOME/thumbnails/large"
bash "$S/cleanup.sh" run nonsense >/dev/null 2>&1
is "an unknown target is refused (exit 2)" "$?" "2"

echo "== wallpaper-menu --list (Nothing theme: dot-matrix previews)"
WM="$ROOT/configs/.local/bin/wallpaper-menu"
if command -v ffmpeg >/dev/null 2>&1 && python3 -c 'import numpy, PIL' 2>/dev/null; then
    fresh
    export XDG_CONFIG_HOME="$TMP/config-$RANDOM"
    mkdir -p "$HOME/walls" "$XDG_CONFIG_HOME/monolith"
    ffmpeg -loglevel error -f lavfi -i testsrc2=size=640x360 -frames:v 1 "$HOME/walls/test.png"
    printf '#!/bin/sh\nexec python3 %s "$@"\n' "$ROOT/nix/nothing/dotmatrix.py" >"$BIN/monolith-dotmatrix"; chmod +x "$BIN/monolith-dotmatrix"
    wl() { PATH="$BIN:$PATH" WALLPAPER_STATIC_DIR="$HOME/walls" bash "$WM" --list image | cut -f2; }
    t=$(wl)
    [[ $t == */wallpaper-menu/thumbs/*.jpg && -s $t ]] && ok "no Nothing theme: the ordinary preview" || ko "no Nothing theme: the ordinary preview ($t)"
    echo '{"version":1,"defaults":{"enabled":true,"wallpaperStyle":"dotmatrix"}}' >"$XDG_CONFIG_HOME/monolith/nothing.json"
    d=$(wl)
    [[ $d == */wallpaper-menu/dots/*.png && -s $d ]] && ok "dot-matrix wallpapers: a dot-matrix preview" || ko "dot-matrix wallpapers: a dot-matrix preview ($d)"
    is "it has the preview's size" "$(python3 -c 'import sys; from PIL import Image; print("%dx%d" % Image.open(sys.argv[1]).size)' "$d")" "480x270"
    is "the look from the shell (WALLPAPER_NOTHING) wins" "$(WALLPAPER_NOTHING='{"enabled":false}' wl)" "$t"
    d2=$(WALLPAPER_NOTHING='{"enabled":true,"wallpaperStyle":"dotmatrix","ledShape":"square"}' wl)
    [[ $d2 == */dots/*.png && $d2 != "$d" ]] && ok "another look, another preview" || ko "another look, another preview ($d2)"
    PATH="$BIN:$PATH" bash "$WM" --clear-cache >/dev/null
    check "--clear-cache removes the dot-matrix previews" test ! -e "$XDG_CACHE_HOME/wallpaper-menu/dots"
    unset XDG_CONFIG_HOME
else
    echo "  skip  ffmpeg or python3 numpy / pillow missing"
fi

echo "== hypr/scripts/lock.sh (MONOLITH lock screen, hyprlock as fallback)"
if command -v flock >/dev/null 2>&1; then
    L="$ROOT/configs/.config/hypr/scripts/lock.sh"
    LB="$TMP/lockbin"; mkdir -p "$LB"
    # fakes: every call is logged in $LOCKLOG; the fake quickshell does what $FAKE_QS says
    cat >"$LB/quickshell" <<'SH'
#!/usr/bin/env bash
echo "quickshell $* PAM=$MONOLITH_LOCK_PAM PRIMARY=$MONOLITH_LOCK_PRIMARY RO=$MONOLITH_SETTINGS_READONLY SHOTS=$(ls "$XDG_RUNTIME_DIR/monolith-lock" | grep -c '\.ppm$') WALLS=$(ls "$XDG_RUNTIME_DIR/monolith-lock" | grep -c '\.wall$') W1=$(cat "$XDG_RUNTIME_DIR/monolith-lock/DP-1.wall" 2>/dev/null)" >>"$LOCKLOG"
case $FAKE_QS in
    lock)  : >"$XDG_RUNTIME_DIR/monolith-lock/secure"; sleep 0.2; exit 0 ;;
    crash) : >"$XDG_RUNTIME_DIR/monolith-lock/secure"; exit 3 ;;
    hang)  sleep 30 ;;
esac
SH
    printf '#!/bin/sh\necho hyprlock >>"$LOCKLOG"\n' >"$LB/hyprlock"
    printf '#!/bin/sh\nexit 1\n' >"$LB/pidof"
    cat >"$LB/hyprctl" <<'SH'
#!/bin/sh
case "$*" in
    "getoption cursor:default_monitor -j") echo "{\"option\": \"cursor:default_monitor\", \"str\": \"${FAKE_PRIMARY:-[[EMPTY]]}\", \"set\": true}" ;;
    "monitors -j") echo '[{"name":"DP-1","focused":false},{"name":"HDMI-A-1","focused":true}]' ;;
esac
SH
    printf '#!/bin/sh\nfor a; do out=$a; done\n: >"$out"\n' >"$LB/grim"
    # awww: what each monitor shows (a path with a colon and a space; HDMI-A-1 shows a plain colour)
    cat >"$LB/awww" <<'SH'
#!/bin/sh
[ "$1" = query ] || exit 1
echo ": DP-1: 1920x1080, scale: 1, currently displaying: image: $HOME/walls/dots: night 1.png"
echo ": HDMI-A-1: 1920x1080, scale: 1, currently displaying: color: 000000"
SH
    chmod +x "$LB"/*
    lockrun() {
        local h="$TMP/lockhome-$RANDOM"
        mkdir -p "$h/run" "$h/.config/quickshell" "$h/.local/state/quickshell-monolith"; chmod 700 "$h/run"
        : >"$h/.config/quickshell/lock.qml"
        LOCKHOME=$h LOCKLOG="$h/log"; : >"$LOCKLOG"
        [[ -n ${SETTINGS_JSON:-} ]] && printf '%s\n' "$SETTINGS_JSON" >"$h/.local/state/quickshell-monolith/settings.json"
        [[ ${NO_QML:-} == 1 ]] && rm -f "$h/.config/quickshell/lock.qml"
        [[ -n ${NOTHING_JSON:-} ]] && { mkdir -p "$h/.config/monolith"; printf '%s\n' "$NOTHING_JSON" >"$h/.config/monolith/nothing.json"; }
        mkdir -p "$h/walls" && : >"$h/walls/dots: night 1.png"
        [[ ${BAD_RUN:-} == 1 ]] && : >"$h/run/monolith-lock"
        env -i PATH="$LB:$PATH" HOME="$h" XDG_RUNTIME_DIR="$h/run" LOCKLOG="$LOCKLOG" FAKE_QS="${FAKE_QS:-lock}" FAKE_PRIMARY="${FAKE_PRIMARY:-}" \
            timeout 20 bash "$L" 2>/dev/null
    }
    FAKE_QS=lock FAKE_PRIMARY=DP-1 lockrun
    check "locks with lock.qml (read-only settings, PAM service chosen)" grep -q "^quickshell -p $LOCKHOME/.config/quickshell/lock.qml PAM=\(hyprlock\|login\) PRIMARY=DP-1 RO=1" "$LOCKLOG"
    check "every monitor is captured before locking" grep -q "SHOTS=2" "$LOCKLOG"
    check "default theme: no wallpaper note (the screenshot is the background)" grep -q "WALLS=0" "$LOCKLOG"
    check "... and the captures are gone after the unlock" bash -c "! compgen -G '$LOCKHOME/run/monolith-lock/*.ppm'"
    check "a clean unlock does not start hyprlock" bash -c "! grep -qx hyprlock '$LOCKLOG'"
    FAKE_QS=lock FAKE_PRIMARY="" lockrun
    check "no main monitor set: the focused one" grep -q "PRIMARY=HDMI-A-1" "$LOCKLOG"
    # Nothing theme: a black lock, and nothing on the screen is captured (privacy)
    NOTHING_JSON='{ "defaults": { "enabled": true } }' FAKE_QS=lock lockrun
    check "Nothing theme on: no monitor is captured" grep -q "SHOTS=0" "$LOCKLOG"
    check "Nothing theme on: the wallpaper each monitor shows is noted for the blurred background" grep -q "WALLS=1 W1=$LOCKHOME/walls/dots: night 1.png$" "$LOCKLOG"
    check "... and the notes are gone after the unlock" bash -c "! compgen -G '$LOCKHOME/run/monolith-lock/*.wall'"
    NOTHING_JSON='{ "defaults": { "enabled": true } }' SETTINGS_JSON='{ "nothing": { "enabled": false } }' FAKE_QS=lock lockrun
    check "Nothing turned off in Settings: the monitors are captured" grep -q "SHOTS=2" "$LOCKLOG"
    NOTHING_JSON='{ "defaults": { "enabled": false } }' SETTINGS_JSON='{ "nothing": { "enabled": true } }' FAKE_QS=lock lockrun
    check "Nothing turned on in Settings: no monitor is captured" grep -q "SHOTS=0" "$LOCKLOG"
    NOTHING_JSON='{ "enabled": true }' FAKE_QS=lock lockrun
    check "a nothing.json without defaults does not turn the theme on" grep -q "SHOTS=2" "$LOCKLOG"
    FAKE_QS=crash lockrun
    check "lock.qml dies while locked: hyprlock takes over" grep -qx hyprlock "$LOCKLOG"
    SETTINGS_JSON='{ "lockScreen": "hyprlock" }' lockrun
    is "Settings > Lock screen = hyprlock: hyprlock only" "$(cat "$LOCKLOG")" "hyprlock"
    SETTINGS_JSON='[1,' lockrun
    check "unreadable settings.json: still the MONOLITH lock" grep -q "^quickshell" "$LOCKLOG"
    NO_QML=1 lockrun
    is "no lock.qml: hyprlock" "$(cat "$LOCKLOG")" "hyprlock"
    BAD_RUN=1 lockrun
    is "the run folder cannot be made (not ours, or a file in the way): still locks, with hyprlock" "$(cat "$LOCKLOG")" "hyprlock"
    t0=$SECONDS; FAKE_QS=hang lockrun
    check "lock.qml never locks: hyprlock after the 5 s watchdog" grep -qx hyprlock "$LOCKLOG"
    (( SECONDS - t0 < 12 )) && ok "... without waiting for the hung process" || ko "... without waiting for the hung process"
    h="$TMP/lockhome-busy"; mkdir -p "$h/run/monolith-lock"; chmod 700 "$h/run"; : >"$h/log"
    ( exec 8>"$h/run/monolith-lock/flock"; flock 8; sleep 2 ) &
    sleep 0.3
    env -i PATH="$LB:$PATH" HOME="$h" XDG_RUNTIME_DIR="$h/run" LOCKLOG="$h/log" FAKE_QS=lock timeout 10 bash "$L" 2>/dev/null
    is "a second lock while one is running does nothing" "$(cat "$h/log")" ""
    wait
else
    echo "  skip: flock is needed"
fi

echo "== hypr/scripts/toggle-gsr.sh (recording without the shell; same pid file as the shell's recorder)"
G="$ROOT/configs/.config/hypr/scripts/toggle-gsr.sh"
GB="$TMP/gsrbin"; mkdir -p "$GB"
# fakes: the recorder logs its options and waits for SIGINT; the pointer is on the second monitor
cat >"$GB/gpu-screen-recorder" <<'SH'
#!/usr/bin/env python3
import signal, sys, time, os
open(os.environ["GSRLOG"], "a").write(" ".join(sys.argv[1:]) + "\n")
signal.signal(signal.SIGINT, lambda *a: sys.exit(0))
time.sleep(30)
SH
cat >"$GB/hyprctl" <<'SH'
#!/bin/sh
case "$*" in
    "-j cursorpos") echo '{"x": 2500, "y": 300}' ;;
    "-j monitors") echo '[{"name":"DP-1","x":0,"y":0,"width":1920,"height":1080},{"name":"HDMI-A-1","x":1920,"y":0,"width":1920,"height":1080}]' ;;
esac
SH
printf '#!/bin/sh\necho "$HOME/Vids"\n' >"$GB/xdg-user-dir"
printf '#!/bin/sh\n:\n' >"$GB/notify-send"
chmod +x "$GB"/*
gh="$TMP/gsrhome"; mkdir -p "$gh/run"; chmod 700 "$gh/run"
grun() { env -i PATH="$GB:$PATH" HOME="$gh" XDG_RUNTIME_DIR="$gh/run" GSRLOG="$gh/log" timeout 10 bash "$G" >/dev/null 2>&1; }
grun
check "starts recording the monitor under the pointer" grep -q "^-w HDMI-A-1 " "$gh/log"
check "... into the XDG videos folder" grep -q " -o $gh/Vids/.*\.mp4$" "$gh/log"
check "pid file and info (start, file) for the shell" bash -c "kill -0 \$(cat '$gh/run/monolith-gsr.pid') && grep -qE '^[0-9]{13}	$gh/Vids/.*\.mp4$' '$gh/run/monolith-gsr.info'"
gpid=$(cat "$gh/run/monolith-gsr.pid" 2>/dev/null)
grun
sleep 0.3
check "run again: the recorder is stopped" bash -c "! kill -0 '$gpid' 2>/dev/null"
check "... and both files are gone" bash -c "[[ ! -e '$gh/run/monolith-gsr.pid' && ! -e '$gh/run/monolith-gsr.info' ]]"

echo "== hypr/scripts/clipboard.sh (stores copies for the clipboard history; fake cliphist, wl-paste, hyprctl)"
C="$ROOT/configs/.config/hypr/scripts/clipboard.sh"
CB="$TMP/clipbin"; mkdir -p "$CB"
ln -sf "$ROOT/tests/fake-cliphist.py" "$CB/cliphist"
# the focused window's class comes from FAKE_CLASS; the offered types (old wl-clipboard) from FAKE_TYPES
cat >"$CB/hyprctl" <<'SH'
#!/bin/sh
[ "$*" = "activewindow -j" ] && printf %s "{\"class\": \"$FAKE_CLASS\"}"
SH
cat >"$CB/wl-paste" <<'SH'
#!/bin/sh
case "$*" in
    --list-types) printf '%s\n' $FAKE_TYPES ;;
    "--type x-kde-passwordManagerHint") printf secret ;;
esac
SH
printf '#!/bin/sh\nexit 1\n' >"$CB/pidof"            # no hyprlock running (whatever runs on this machine)
chmod +x "$CB"/*
ch="$TMP/cliphome"; mkdir -p "$ch/run" "$ch/state/quickshell-monolith"; chmod 700 "$ch/run"
crun() { env -i PATH="$CB:$PATH" HOME="$ch" XDG_RUNTIME_DIR="$ch/run" XDG_STATE_HOME="$ch/state" FAKE_CLIPHIST_DB="$ch/db.json" "$@" bash "$C" store; }
items() { jq '.items | length' "$ch/db.json" 2>/dev/null || echo 0; }
csettings() { printf '%s\n' "$1" >"$ch/state/quickshell-monolith/settings.json"; }
csettings '{}'
printf 'hello' | crun FAKE_CLASS=firefox
check "a copy is stored" test "$(items)" = 1
check "... and its time is appended to clip-times (event for the shell)" grep -qE '^[0-9]{13}	1$' "$ch/state/monolith/clip-times"
csettings '{"clipHistory": false}'
printf 'paused' | crun FAKE_CLASS=firefox
check "history off: nothing stored" test "$(items)" = 1
csettings '{}'
mkdir -p "$ch/run/monolith-lock" && : >"$ch/run/monolith-lock/secure"
printf 'locked' | crun FAKE_CLASS=firefox
check "session locked: nothing stored" test "$(items)" = 1
rm -f "$ch/run/monolith-lock/secure"
printf 'pw1' | crun FAKE_CLASS=firefox CLIPBOARD_STATE=sensitive
printf 'pw2' | crun FAKE_CLASS=firefox FAKE_TYPES="text/plain x-kde-passwordManagerHint"
check "sensitive copies skipped (CLIPBOARD_STATE, and the hint itself with an older wl-clipboard)" test "$(items)" = 1
csettings '{"clipSensitive": false}'
printf 'pw3' | crun FAKE_CLASS=firefox CLIPBOARD_STATE=sensitive
check "... unless sensitive copies are allowed" test "$(items)" = 2
csettings '{}'
printf 'secret' | crun FAKE_CLASS=org.keepassxc.KeePassXC
check "a copy from an ignored app (default list, case ignored) is skipped" test "$(items)" = 2
csettings '{"clipIgnore": " Firefox , foo"}'
printf 'web' | crun FAKE_CLASS=firefox
check "... the user's own list too" test "$(items)" = 2
csettings '{"clipMax": 2}'
printf 'a' | crun FAKE_CLASS=x; printf 'b' | crun FAKE_CLASS=x
check "the item limit is passed to cliphist" test "$(items)" = 2
# a PATH with no cliphist even on a machine that has it (cat only: the script drains the copy)
mkdir -p "$TMP/noclip" && ln -sf "$(command -v cat)" "$TMP/noclip/cat"
check "without cliphist: nothing to do, no error" bash -c "printf x | env -i PATH='$TMP/noclip' HOME='$ch' '$BASH' '$C' store && env -i PATH='$TMP/noclip' HOME='$ch' '$BASH' '$C' watch"

echo "== monolith-shots (screenshots sorted by game / app; fake hyprctl and Steam library, real processes)"
SHOT="$ROOT/configs/.local/bin/monolith-shots"
SH_="$TMP/shots"; SB="$SH_/bin"; sh_home="$SH_/home"; SR="$sh_home/Pictures/Screenshots"
mkdir -p "$SB" "$sh_home/.config" "$sh_home/.local/share/Steam/steamapps"
cat >"$SB/hyprctl" <<'SH'
#!/usr/bin/env bash
[[ -e $SHOTS_FAKE/down ]] && exit 1
case $2 in clients) cat "$SHOTS_FAKE/clients.json" ;; monitors) cat "$SHOTS_FAKE/monitors.json" ;; esac
SH
chmod +x "$SB/hyprctl"
printf '[{"name":"DP-1","x":0,"y":0,"width":1920,"height":1080,"scale":1,"transform":0,"focused":true,"activeWorkspace":{"id":1},"specialWorkspace":{"id":0}}]' >"$SH_/monitors.json"
printf '"AppState"\n{\n\t"appid"\t\t"105600"\n\t"name"\t\t"Terraria"\n\t"installdir"\t\t"Terraria"\n}\n' >"$sh_home/.local/share/Steam/steamapps/appmanifest_105600.acf"
printf '"AppState"\n{\n\t"appid"\t\t"999"\n\t"name"\t\t"Hollow Knight: Silksong"\n\t"installdir"\t\t"Silksong"\n}\n' >"$sh_home/.local/share/Steam/steamapps/appmanifest_999.acf"
printf '"AppState"\n{\n\t"appid"\t\t"1493710"\n\t"name"\t\t"Proton Experimental"\n\t"installdir"\t\t"Proton - Experimental"\n}\n' >"$sh_home/.local/share/Steam/steamapps/appmanifest_1493710.acf"
# real processes for /proc: a Steam game (its environment), a native Terraria, gamescope with a game inside, a plain app
SLEEP=$(command -v sleep)
env SteamAppId=252950 "$SLEEP" 300 & p_rl=$!
cp "$SLEEP" "$SH_/Terraria.bin.x86_64"
"$SH_/Terraria.bin.x86_64" 300 & p_tr=$!
env SteamAppId=999 "$SLEEP" 300 & p_new=$!
env SteamAppId=1493710 "$SLEEP" 300 & p_proton=$!
# a copy of bash named gamescope: /proc shows it as gamescope, as the real one (a script would show bash)
cp "$BASH" "$SH_/gamescope"
"$SH_/gamescope" -c "env SteamAppId=105600 '$SLEEP' 300 & wait" & p_gs=$!
"$SLEEP" 300 & p_app=$!
stop_shots() { pkill -P "$p_gs" 2>/dev/null; kill "$p_rl" "$p_tr" "$p_new" "$p_proton" "$p_gs" "$p_app" 2>/dev/null; }
trap 'stop_shots; rm -rf "$TMP"' EXIT
sleep 0.3
win() { # win <address> <pid> <class> <title> <x> <y> <w> <h> [fullscreen]
    printf '{"address":"%s","pid":%s,"class":"%s","title":"%s","at":[%s,%s],"size":[%s,%s],"fullscreen":%s,"floating":false,"mapped":true,"hidden":false,"workspace":{"id":1},"focusHistoryID":0}' "${@:1:8}" "${9:-0}"
}
clients() { local IFS=,; printf '[%s]' "$*" >"$SH_/clients.json"; }
shots() { env -u XDG_STATE_HOME -u XDG_CONFIG_HOME HOME="$sh_home" SHOTS_FAKE="$SH_" PATH="$SB:$PATH" python3 -I "$SHOT" "$@"; }
folder() { local p; p=$(shots path --root "$SR" --name shot "$@"); p=${p#"$SR"/}; printf '%s' "${p%/*}"; }

clients "$(win 0x1 "$p_rl" x-game 'Rocket League (64-bit, DX11, Cooked)' 0 0 1920 1080 1)"
is "a fullscreen Steam game (SteamAppId of its process): its own folder" "$(folder --kind screen --monitor DP-1)" "rocket-league"
check "... the folder is created" test -d "$SR/rocket-league"
f=$(shots path --root "$SR" --name shot --kind screen --monitor DP-1)
is "a free name" "${f##*/}" "shot.png"
touch "$f"
is "a name already taken gets -1" "$(shots path --root "$SR" --name shot --kind screen --monitor DP-1)" "$SR/rocket-league/shot-1.png"
is "split by kind: <folder>/<kind>/" "$(folder --kind screen --monitor DP-1 --split-kind)" "rocket-league/screen"
is "sorting off: the top of the folder" "$(shots path --root "$SR" --name top --kind screen --no-sort)" "$SR/top.png"
check "the index says why (and keeps no window title)" bash -c "grep -q 'Steam app 252950' '$sh_home/.local/state/monolith/screenshots/index.json' && ! grep -q 'Cooked' '$sh_home/.local/state/monolith/screenshots/index.json'"

clients "$(win 0x2 "$p_tr" Terraria.bin.x86_64 'Terraria: Dig Peon, Dig!' 100 100 800 600)"
is "window mode, native Terraria (process + title): terraria" "$(folder --kind window --address 0x2)" "terraria"
clients "$(win 0x3 "$p_new" steam_app_999 'Hollow Knight Silksong' 0 0 1920 1080 1)"
is "a game seen for the first time: a folder named from the Steam library" "$(folder --kind screen)" "hollow-knight-silksong"
clients "$(win 0x4 "$p_gs" gamescope 'gamescope' 0 0 1920 1080 1)"
is "gamescope: the game is found among its children" "$(folder --kind screen)" "terraria"
clients "$(win 0x5 "$p_proton" steam_proton 'x' 0 0 1920 1080 0)"
is "Proton's own app id is not a game" "$(folder --kind screen)" "desktop"
clients "$(win 0x6 "$p_app" firefox 'Rocket League - Wikipedia' 0 0 1920 1080 1)"
is "a fullscreen browser is desktop (even with a game in its title)" "$(folder --kind screen)" "desktop"
clients "$(win 0x1 "$p_rl" x-game 'Rocket League' 0 0 1500 1080)" "$(win 0x6 "$p_app" firefox 'web' 1500 0 420 1080)"
is "a region mostly over the game: the game" "$(folder --kind region --rect 100,100,800,600)" "rocket-league"
is "a region half over each window: desktop" "$(folder --kind region --rect 1100,100,800,600)" "desktop"
is "slurp's geometry works too" "$(folder --kind region --geometry '100,100 800x600')" "rocket-league"
clients "$(win 0x2 "$p_tr" RocketLeague 'x' 0 0 1920 1080 1)"
is "contradictory evidence (Terraria's process, Rocket League's class): desktop" "$(folder --kind screen)" "desktop"
clients "$(win 0x7 "$p_app" mpv 'video.mkv' 0 0 1920 1080 1)"
is "a fullscreen app: named after its class" "$(folder --kind screen)" "mpv"
clients "$(win 0x7 "$p_app" mpv 'video.mkv' 0 0 1920 1080 0)"
is "the same app in a window: desktop" "$(folder --kind screen)" "desktop"
is "... its own folder with --by apps" "$(folder --kind screen --by apps)" "mpv"
clients "$(win 0x7 "$p_app" mpv 'video.mkv' 100 100 800 600 0)" "$(win 0x6 "$p_app" firefox 'web' 1000 100 800 600 0)"
is "a window captured in window mode counts as fullscreen: its app's folder" "$(folder --kind window --address 0x7)" "mpv"
is "... split by kind: <app>/window/" "$(folder --kind window --address 0x7 --split-kind)" "mpv/window"
is "... a browser window stays desktop" "$(folder --kind window --address 0x6)" "desktop"
is "... a region over the same window stays desktop" "$(folder --kind region --rect 150,150,500,400)" "desktop"
is "... a window that is gone: desktop" "$(folder --kind window --address 0x99)" "desktop"
clients "$(win 0x8 "$p_app" 'Minecraft* 1.21.4' 'Minecraft' 0 0 1920 1080 0)"
mkdir -p "$sh_home/.config/monolith"
printf '{"rules": [{"folder": "Minecraft", "class": "^minecraft"}]}' >"$sh_home/.config/monolith/screenshot-rules.json"
is "a user rule wins" "$(folder --kind screen)" "minecraft"
rm -f "$sh_home/.config/monolith/screenshot-rules.json"
clients
is "only the desktop: desktop" "$(folder --kind screen)" "desktop"
touch "$SH_/down"
is "Hyprland not reachable: desktop" "$(folder --kind screen)" "desktop"
rm -f "$SH_/down"
stop_shots

# sorting old and loose screenshots
png() { # png <file> <seed> [text]: a 1x1 PNG, with a tEXt chunk when text is given
    python3 -I - "$@" <<'PY'
import struct, sys, zlib
f, seed = sys.argv[1], int(sys.argv[2]); text = sys.argv[3] if len(sys.argv) > 3 else ""
def chunk(t, b): return struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b) & 0xffffffff)
out = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
if text: out += chunk(b"tEXt", b"Title\0" + text.encode())
out += chunk(b"IDAT", zlib.compress(bytes([0, seed % 256, seed // 256 % 256, 7]))) + chunk(b"IEND", b"")
open(f, "wb").write(out)
PY
}
rm -rf "$SR" "$sh_home/.local/state"
mkdir -p "$SR/terraria" "$sh_home/Imagens"
printf 'XDG_PICTURES_DIR="$HOME/Imagens"\n' >"$sh_home/.config/user-dirs.dirs"
png "$sh_home/Pictures/2026-11-11_00-41-03.png" 1
png "$sh_home/Pictures/family.png" 2
png "$sh_home/Imagens/20261201_10h10m10s_grim.png" 3
png "$SR/meme.png" 4
png "$SR/2026-10-01_12-00-00.png" 5 "Rocket League replay"
png "$SR/terraria/a.png" 6; png "$SR/terraria/b.png" 6; png "$SR/copy.png" 6
png "$SR/new.png" 7
touch -d '2026-12-01 12:00' "$SR"/*.png "$sh_home/Pictures"/*.png "$sh_home/Imagens"/*.png "$SR/terraria/a.png"
touch -d '2026-12-02 12:00' "$SR/terraria/b.png"
touch "$SR/new.png"
out=$(shots sort --root "$SR" --json)
is "sort: 4 filed, 2 duplicates set aside" "$(jq -c '[.moved, .duplicates]' <<<"$out")" "[4,2]"
check "the shell's old name in ~/Pictures: desktop, same name" test -f "$SR/desktop/2026-11-11_00-41-03.png"
check "grim's name in the XDG pictures folder: standard name" test -f "$SR/desktop/2026-12-01_10-10-10.png"
check "a picture that is not a screenshot stays in ~/Pictures" test -f "$sh_home/Pictures/family.png"
check "a name without a date keeps it after the date" test -f "$SR/desktop/2026-12-01_12-00-00_meme.png"
check "the PNG's metadata names the game" test -f "$SR/rocket-league/2026-10-01_12-00-00.png"
check "a loose copy of a sorted file goes to _duplicates" test -f "$SR/_duplicates/2026-12-01_12-00-00_copy.png"
check "of two identical sorted files the older stays" bash -c "test -f '$SR/terraria/a.png' && test -f '$SR/_duplicates/b.png' && test ! -e '$SR/terraria/b.png'"
check "a file just written is left alone" test -f "$SR/new.png"
is "nothing was deleted (9 images before, 9 after)" "$(find "$sh_home" -name '*.png' | wc -l)" "9"
is "a second sort moves nothing" "$(shots sort --root "$SR" --json | jq -c '[.moved, .duplicates]')" "[0,0]"
check "explain says why" bash -c "env -u XDG_STATE_HOME HOME='$sh_home' python3 -I '$SHOT' explain '$SR/rocket-league/2026-10-01_12-00-00.png' | grep -q 'file name / metadata'"
is "status counts the folders" "$(shots status --root "$SR" --json | jq -c '[.folders.desktop, .folders.terraria, .duplicates]')" "[3,1,2]"
is "undo puts the last run back" "$(shots undo --json | jq .undone)" "6"
check "... to the old places and names" bash -c "test -f '$sh_home/Pictures/2026-11-11_00-41-03.png' && test -f '$sh_home/Imagens/20261201_10h10m10s_grim.png' && test -f '$SR/meme.png' && test -f '$SR/terraria/b.png'"
check "... and the folders it made, empty again, are gone" test ! -e "$SR/rocket-league"
is "a second undo has nothing left" "$(shots undo --json | jq .undone)" "0"
is "sorting off: the old places go to the top of the folder, loose files stay" "$(shots sort --root "$SR" --no-sort --json | jq -c '[.moved, (.folders | keys)]')" '[2,["."]]'
check "... the old name in the folder itself" test -f "$SR/2026-11-11_00-41-03.png"
check "move files one by hand, and a sort leaves it" bash -c "f=\$(env -u XDG_STATE_HOME -u XDG_CONFIG_HOME HOME='$sh_home' PATH='$SB:$PATH' SHOTS_FAKE='$SH_' python3 -I '$SHOT' move '$SR/meme.png' terraria) && test -f \"\$f\" && env -u XDG_STATE_HOME -u XDG_CONFIG_HOME HOME='$sh_home' PATH='$SB:$PATH' SHOTS_FAKE='$SH_' python3 -I '$SHOT' sort --root '$SR' >/dev/null && test -f \"\$f\""
check "the journal lists every move" test "$(wc -l <"$sh_home/.local/state/monolith/screenshots/moves.jsonl")" -ge 17
check "the settings' folder without --root" bash -c "mkdir -p '$sh_home/.local/state/quickshell-monolith' && printf '{\"captureDir\": \"~/Shots\"}' >'$sh_home/.local/state/quickshell-monolith/settings.json' && env -u XDG_STATE_HOME -u XDG_CONFIG_HOME HOME='$sh_home' PATH='$SB:$PATH' SHOTS_FAKE='$SH_' python3 -I '$SHOT' path --name x --kind screen | grep -qx '$sh_home/Shots/desktop/x.png'"

echo
printf 'passed: %s   failed: %s\n' "$PASS" "$FAIL"
(( FAIL == 0 ))
