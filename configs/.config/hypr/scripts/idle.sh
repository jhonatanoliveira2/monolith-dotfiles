#!/usr/bin/env bash
# idle.sh - keeps hypridle running for the whole session (hypr/modules/autostart.lua). hypridle locks the session
# before the computer sleeps; when it died, a closed lid left the session open. It is started again when it fails,
# waiting longer each time, and left alone when it ends by itself or is stopped on purpose (exit 0, SIGTERM,
# SIGINT). Six failures in a row, each within a minute of its start, and it gives up: the session is over or the
# configuration is broken.
set -u
# give_up <reason>: from then on only the shell's own buttons lock before sleeping (sleep.sh)
give_up() {
    local lang text="The idle daemon stopped ($1): closing the lid will not lock the session."
    lang=$(jq -r '.language? // empty' "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell-monolith/settings.json" 2>/dev/null)
    [[ ${lang:-${LANG:-}} == pt* ]] && text="O hypridle parou ($1): fechar a tampa não vai bloquear a sessão."
    echo "idle.sh: $1, giving up" >&2
    notify-send -u critical -a MONOLITH MONOLITH "$text" 2>/dev/null
    exit 1
}
command -v hypridle >/dev/null 2>&1 || give_up "hypridle: not found"
pause=${MONOLITH_IDLE_PAUSE:-2} fails=0
while :; do
    began=$SECONDS
    hypridle
    rc=$?
    case $rc in 0 | 130 | 143) exit 0 ;; esac
    (( SECONDS - began >= 60 )) && fails=0
    fails=$(( fails + 1 ))
    (( fails >= 6 )) && give_up "hypridle: $rc"
    echo "idle.sh: hypridle exited with code $rc, starting it again" >&2
    for (( i = 0; i < fails; i++ )); do sleep "$pause"; done
done
