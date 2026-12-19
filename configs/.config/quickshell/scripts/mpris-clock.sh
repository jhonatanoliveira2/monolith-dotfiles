#!/usr/bin/env bash
# mpris-clock.sh <bus name> [once] - the Position of an MPRIS player that only gives whole seconds (YouTube Music).
# Prints the position (microseconds) at the moment it changes, which is the only moment it is exact: three changes,
# or what there is in 12 seconds (the track is loading). With "once": prints the position as it is now.
# Used by services/Media.qml. Exit 1: the player is gone or does not answer; 2: busctl is missing.
command -v busctl >/dev/null || exit 2
get() {
    local v
    v=$(busctl --user --timeout=2 get-property "$1" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player Position 2>/dev/null) || exit 1
    pos=${v#x }
}
get "$1"
[[ ${2:-} == once ]] && { echo "$pos"; exit 0; }
last=$pos n=0
while (( n < 3 && SECONDS < 12 )); do
    sleep 0.05
    get "$1"
    [[ $pos == "$last" ]] && continue
    echo "$pos"
    n=$(( n + 1 ))
    # the next one is most of a second away; a change during the sleep was not seen happening, so it does not count
    sleep 0.5
    get "$1"
    last=$pos
done
