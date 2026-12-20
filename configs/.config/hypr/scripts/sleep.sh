#!/usr/bin/env bash
# sleep.sh - suspends or hibernates, only once the session is locked (the shell's buttons, the lock screen, the
# battery's critical action and hypridle's idle timer run it).
#   sleep.sh suspend | hibernate [--force]
#
# hypridle also locks before sleep (before_sleep_cmd, also for the lid and the power key), but it may not be
# running, and the lock itself may fail: without this the computer woke up with the session open. The compositor
# says whether the session is locked (`hyprctl locked`); when it does not answer, the lock's own marker does
# ($RUN/secure, with $RUN/flock held: a lock that died leaves the marker behind). If the lock does not come up, the
# computer stays awake and a notification says so, except with --force (battery about to die: losing the work is worse).
set -u
action=${1:-} force=${2:-}
case $action in suspend | hibernate) ;; *) echo "usage: $0 suspend | hibernate [--force]" >&2; exit 2 ;; esac
here=$(cd "$(dirname "$0")" && pwd)
RUN="${XDG_RUNTIME_DIR:-/tmp}/monolith-lock"

is_locked() {
    case $(hyprctl locked 2>/dev/null) in
        true) return 0 ;;
        false) return 1 ;;
    esac
    pidof hyprlock >/dev/null 2>&1 && return 0
    command -v flock >/dev/null 2>&1 && [[ -O $RUN && -e $RUN/secure && -e $RUN/flock ]] && ! flock -n "$RUN/flock" true 2>/dev/null
}
# tell <en> <pt>
tell() {
    local text=$1 lang
    lang=$(jq -r '.language? // empty' "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell-monolith/settings.json" 2>/dev/null)
    [[ ${lang:-${LANG:-}} == pt* ]] && text=$2
    echo "sleep.sh: $1" >&2
    notify-send -u critical -a MONOLITH MONOLITH "$text" 2>/dev/null
}

if ! is_locked; then
    setsid -f bash "$here/lock.sh" >/dev/null 2>&1 </dev/null
    # tenths of a second: lock.sh gives its own lock 5 s before it falls back to hyprlock
    for (( i = 0; i < ${MONOLITH_LOCK_WAIT:-100}; i++ )); do is_locked && break; sleep 0.1; done
    if ! is_locked; then
        if [[ $force != --force ]]; then
            tell "The session could not be locked, so the computer was not put to sleep." \
                 "Não foi possível bloquear a sessão, então o computador não foi suspenso."
            exit 1
        fi
        echo "sleep.sh: the session could not be locked; going to sleep anyway (--force)" >&2
    fi
fi
systemctl "$action" || { tell "The system refused to sleep." "O sistema não aceitou suspender."; exit 1; }
