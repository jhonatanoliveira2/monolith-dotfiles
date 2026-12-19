#!/usr/bin/env bash
# lock.sh - locks the session (SUPER+Z, hypridle, `loginctl lock-session`, the shell's Lock buttons).
#
# The MONOLITH lock screen is ~/.config/quickshell/lock.qml, a Quickshell process of its own (see that file).
# hyprlock (hypr/hyprlock.conf) stays as the fallback, and is used:
#   - when Settings > Session > Lock screen is "hyprlock" (settings.json: "lockScreen": "hyprlock");
#   - when quickshell or lock.qml is missing;
#   - when lock.qml has not locked the session after 5 s (a QML error, no ext-session-lock...);
#   - when lock.qml dies while the session is locked (Hyprland keeps it locked; hyprlock takes it over thanks to
#     misc:allow_session_lock_restore in hypr/modules/core.lua).
# Only one lock at a time (flock). Before locking, every monitor is captured (grim, PPM, in
# $XDG_RUNTIME_DIR/monolith-lock, a folder only the user can read) for the default theme's blurred background;
# the captures are deleted when the lock ends. With the Nothing theme nothing on the screen is captured (privacy):
# its lock shows the wallpaper each monitor displays (awww / swww query, the dot-matrix copy when the theme draws
# one), blurred, under its dot grid; the path is noted in $RUN/<monitor>.wall, deleted with the lock as well.
set -u
RUN="${XDG_RUNTIME_DIR:-/tmp}/monolith-lock"
# a run folder that cannot be made or is not ours (another user made /tmp/monolith-lock): lock anyway, with
# hyprlock - the session is never left open
if ! { mkdir -p "$RUN" && [[ -O $RUN && ! -L $RUN ]] && chmod 700 "$RUN"; } 2>/dev/null; then
    pidof hyprlock >/dev/null 2>&1 || exec hyprlock
    exit 0
fi
exec 9>"$RUN/flock"
flock -n 9 || exit 0                      # already locked (or locking)
pidof hyprlock >/dev/null 2>&1 && exit 0

SETTINGS="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell-monolith/settings.json"
LOCK_QML="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/lock.qml"
QS=$(command -v quickshell || command -v qs || true)

cleanup() { rm -f "$RUN"/*.ppm "$RUN"/*.wall "$RUN/secure"; }
fallback() { cleanup; exec hyprlock; }

engine=monolith
if command -v jq >/dev/null 2>&1 && [[ -r $SETTINGS ]]; then
    engine=$(jq -r 'if type == "object" then (.lockScreen // "monolith") else "monolith" end' "$SETTINGS" 2>/dev/null) || engine=monolith
fi
[[ $engine != hyprlock && -n $QS && -r $LOCK_QML ]] || fallback

# the Nothing theme is on (as core/Nothing.qml decides): nothing.json has its defaults, and "enabled" comes from
# the overrides in settings.json, else from those defaults
nothing=false
NOTHING_JSON="${XDG_CONFIG_HOME:-$HOME/.config}/monolith/nothing.json"
if command -v jq >/dev/null 2>&1 && [[ -r $NOTHING_JSON ]]; then
    def=$(jq -r 'if type == "object" and (.defaults | type) == "object" then (.defaults.enabled == true | tostring) else "none" end' "$NOTHING_JSON" 2>/dev/null)
    over=$(jq -r 'if type == "object" and (.nothing | type) == "object" and (.nothing | has("enabled")) then (.nothing.enabled == true | tostring) else "" end' "$SETTINGS" 2>/dev/null)
    [[ $def == true || $def == false ]] && nothing=${over:-$def}
fi

pam=login
[[ -e /etc/pam.d/hyprlock ]] && pam=hyprlock     # hyprlock's own service: present on Arch and with programs.hyprlock on NixOS

# the main monitor: the shell's (Settings > Display), else the focused one
primary="" outputs=""
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    primary=$(hyprctl getoption cursor:default_monitor -j 2>/dev/null | jq -r '.str // empty' 2>/dev/null)
    [[ $primary == "[[EMPTY]]" ]] && primary=""
    mons=$(hyprctl monitors -j 2>/dev/null)
    [[ -n $primary ]] || primary=$(jq -r '.[] | select(.focused) | .name' <<<"$mons" 2>/dev/null | head -n 1)
    outputs=$(jq -r '.[].name' <<<"$mons" 2>/dev/null)
fi

cleanup
if [[ $nothing != true ]] && command -v grim >/dev/null 2>&1; then
    for o in $outputs; do grim -t ppm -o "$o" "$RUN/$o.ppm" 2>/dev/null & done
    wait
elif [[ $nothing == true ]]; then
    ww=$(command -v awww || command -v swww || true)
    if [[ -n $ww ]]; then
        # ": DP-1: 1920x1080, scale: 1, currently displaying: image: /path" (a plain colour has no image)
        "$ww" query 2>/dev/null | sed -n 's/^: \([^:]*\): .*currently displaying: image: \(.*\)$/\1\t\2/p' |
            while IFS=$'\t' read -r o img; do
                [[ -n $o && $o != */* && -r $img ]] && printf '%s' "$img" >"$RUN/$o.wall"
            done
    fi
fi

MONOLITH_SETTINGS_READONLY=1 MONOLITH_LOCK_PAM=$pam MONOLITH_LOCK_PRIMARY=$primary \
    "$QS" -p "$LOCK_QML" >"$RUN/log" 2>&1 9>&- &
pid=$!

# watchdog: lock.qml writes $RUN/secure once the compositor confirms the lock
for _ in $(seq 50); do
    [[ -e $RUN/secure ]] && break
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
done
if [[ ! -e $RUN/secure ]]; then
    kill "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
    echo "lock.sh: lock.qml did not lock the session, using hyprlock (log: $RUN/log)" >&2
    fallback
fi

wait "$pid"
rc=$?
cleanup
(( rc == 0 )) && exit 0
# it died while locked: the session is still locked, hyprlock takes it over
echo "lock.sh: lock.qml exited with code $rc while locked, using hyprlock (log: $RUN/log)" >&2
exec hyprlock
