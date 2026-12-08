#!/usr/bin/env bash
# clipboard.sh - the clipboard history behind the shell's clipboard overlay (Super+V, services/Clipboard.qml).
#   clipboard.sh watch   started by hypr/modules/autostart.lua: one wl-paste watcher for text, one for images
#   clipboard.sh store   run by those watchers on each copy (the copied data on stdin), stores it with cliphist
# Nothing is stored:
#   - while the history is off (Settings > Clipboard, settings.json "clipHistory": false);
#   - while the session is locked (the MONOLITH lock screen or hyprlock);
#   - when the copy is marked sensitive (password managers: x-kde-passwordManagerHint = secret), unless
#     "clipSensitive" is false;
#   - when the focused window's class is in "clipIgnore" (comma separated, case ignored).
# Each stored copy appends "<ms>\t<cliphist id>" to $XDG_STATE_HOME/monolith/clip-times: the shell reads the
# times from it ("5 min ago") and watches it to update the list (no polling). Without cliphist it does nothing.
set -u
STATE=${XDG_STATE_HOME:-$HOME/.local/state}
SETTINGS=$STATE/quickshell-monolith/settings.json
TIMES=$STATE/monolith/clip-times
RUN=${XDG_RUNTIME_DIR:-/tmp}

case ${1:-} in
watch)
    command -v wl-paste >/dev/null 2>&1 && command -v cliphist >/dev/null 2>&1 || exit 0
    mkdir -p "$RUN/monolith-clip" "${TIMES%/*}" || exit 1
    # one pair of watchers per Wayland display (autostart can run again in the same session)
    exec 9>"$RUN/monolith-clip/watch-${WAYLAND_DISPLAY:-wayland}.lock"
    flock -n 9 || exit 0
    self=$(readlink -f "$0")
    wl-paste --type text --watch bash "$self" store 9>&- &
    wl-paste --type image --watch bash "$self" store 9>&- &
    wait
    ;;
store)
    skip() { cat >/dev/null; exit 0; }
    command -v cliphist >/dev/null 2>&1 || skip

    enabled=true max=500 sensitive=true ignore="org.keepassxc.KeePassXC,Bitwarden,1Password"
    if command -v jq >/dev/null 2>&1 && [[ -r $SETTINGS ]]; then
        IFS=$'\t' read -r enabled max sensitive ignore < <(jq -r 'if type == "object" then . else {} end
            | [ (if has("clipHistory") then .clipHistory else true end),
                (.clipMax // 500),
                (if has("clipSensitive") then .clipSensitive else true end),
                (.clipIgnore // "org.keepassxc.KeePassXC,Bitwarden,1Password") ] | @tsv' "$SETTINGS" 2>/dev/null) \
            || { enabled=true max=500 sensitive=true; }
    fi
    [[ $enabled == true ]] || skip
    [[ $max =~ ^[0-9]+$ ]] && (( max > 0 )) || max=500

    # locked: lock.qml keeps $RUN/monolith-lock/secure while the session is locked; hyprlock is the fallback
    [[ -e $RUN/monolith-lock/secure ]] && skip
    pidof hyprlock >/dev/null 2>&1 && skip

    state=${CLIPBOARD_STATE:-}
    if [[ $sensitive == true ]]; then
        [[ $state == sensitive ]] && skip
        # older wl-clipboard (no CLIPBOARD_STATE): look for the password managers' hint ourselves
        if [[ -z $state ]] && wl-paste --list-types 2>/dev/null | grep -qx 'x-kde-passwordManagerHint'; then
            [[ $(wl-paste --type x-kde-passwordManagerHint 2>/dev/null) == secret ]] && skip
        fi
    elif [[ $state == sensitive ]]; then
        state=data                         # cliphist skips "sensitive" itself: the user asked to keep them
    fi

    if [[ -n $ignore ]] && command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        cls=$(hyprctl activewindow -j 2>/dev/null | jq -r '.class // empty' 2>/dev/null)
        if [[ -n $cls ]]; then
            IFS=',' read -ra apps <<<"$ignore"
            for a in "${apps[@]}"; do
                a=${a#"${a%%[![:space:]]*}"}; a=${a%"${a##*[![:space:]]}"}
                [[ -n $a && ${a,,} == "${cls,,}" ]] && skip
            done
        fi
    fi

    CLIPBOARD_STATE=$state cliphist -max-items "$max" store || exit 0
    # cleared or empty clipboard: nothing new to time
    [[ $state == "" || $state == data ]] || exit 0
    id=$(cliphist list 2>/dev/null | head -n 1 | cut -f 1)
    [[ $id =~ ^[0-9]+$ ]] || exit 0
    mkdir -p "${TIMES%/*}" && printf '%s\t%s\n' "$(date +%s%3N)" "$id" >>"$TIMES"
    ;;
*)
    echo "usage: ${0##*/} watch | store" >&2
    exit 2
    ;;
esac
