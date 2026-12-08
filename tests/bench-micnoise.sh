#!/usr/bin/env bash
# Microphone noise suppression bench: every installed engine of Settings > Microphone, run as the shell builds it.
#
#   tests/bench-micnoise.sh SPEECH.wav [BABBLE.wav]       (any speech recording of 25 s or more; BABBLE: other voices)
#   ENGINES="rnnoise speex" tests/bench-micnoise.sh ...   only these engines
#   MICNOISE_PARAMS='{"webrtc":{"transient":1}}' ...      engine settings (Settings.micNoiseParams) other than the defaults
#
# For each engine, the shell itself (tests/qml/services.qml, MONOLITH_TEST=micfxconf) writes the pipewire -c file of
# its chain, with the node names changed to monolith_bench_* so it runs beside the real Monolith Mic without
# touching it. pw-loopback stands in for the microphone: tests/micnoise_bench.py makes a clip (fan, keyboard, room
# noise, alone and over speech, then clean speech), pw-cat plays it into the loopback, the chain captures its
# other side and pw-record records Monolith Mic. Scores: noise reduction, SI-SDR gain on noisy speech, how much clean
# speech changes, the engine's own latency (against a plain copy) and the CPU / memory of the chain's process.
#
# Needs a running PipeWire, pw-cat / pw-record, qs (Quickshell) and python3 with numpy. Not part of the CI: it plays
# audio through PipeWire in real time (about 45 s per engine). Nothing is installed; the user's defaults are kept.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$ROOT/configs/.config/quickshell"
[ $# -ge 1 ] && [ -f "$1" ] || { sed -n '2,6p' "$0"; exit 2; }
for c in pipewire pw-cat pw-record pw-cli python3; do command -v "$c" >/dev/null || { echo "missing: $c" >&2; exit 2; }; done
QS=$(command -v qs || command -v quickshell) || { echo "missing: qs" >&2; exit 2; }
python3 -c 'import numpy' 2>/dev/null || { echo "missing: python3 numpy" >&2; exit 2; }

TMP=$(mktemp -d)
pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT
src_before=$(pactl get-default-source 2>/dev/null) sink_before=$(pactl get-default-sink 2>/dev/null)

echo "== test clip"
python3 -I "$ROOT/tests/micnoise_bench.py" prepare "$1" ${2:+"$2"} "$TMP/clip" || exit 1

echo "== chains written by the shell"
h=$TMP/harness
mkdir -p "$h/shell" "$h/run" "$h/state/quickshell-monolith"; chmod 700 "$h/run"
[ -n "${MICNOISE_PARAMS:-}" ] && printf '{ "micNoiseParams": %s }\n' "$MICNOISE_PARAMS" >"$h/state/quickshell-monolith/settings.json"
cp "$ROOT/tests/qml/services.qml" "$h/shell/shell.qml"
for d in core services components scripts dash lock capture clip widgets; do ln -s "$SHELL_DIR/$d" "$h/shell/$d"; done   # services import clip/ and widgets/
# the real HOME (plugins in ~/.local/lib/ladspa, ~/.lv2), a throwaway state dir (settings.json)
env -i PATH="$PATH" HOME="$HOME" USER="${USER:-}" XDG_RUNTIME_DIR="$h/run" XDG_STATE_HOME="$h/state" LANG=C.UTF-8 QT_QPA_PLATFORM=offscreen \
    DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent MONOLITH_NO_FX=1 MONOLITH_TEST=micfxconf MONOLITH_TEST_SOURCE=monolith_bench_src \
    ${LADSPA_PATH:+LADSPA_PATH="$LADSPA_PATH"} ${LV2_PATH:+LV2_PATH="$LV2_PATH"} \
    timeout 30 dbus-run-session -- "$QS" -p "$h/shell" >"$h/log" 2>&1
sed -i 's/\x1b\[[0-9;]*m//g' "$h/log"
grep -q 'RESULT conf_baseline=' "$h/log" || { echo "the harness wrote no chain:"; tail -n 20 "$h/log"; exit 1; }

# the stand-in microphone: pw-loopback makes a sink (pw-cat plays the clip into it) whose other side is a source,
# monolith_bench_src, that the chain captures like a real mic (priority 0: never picked as a default)
pw-loopback -n monolith_bench --channels 1 \
    --capture-props 'media.class=Audio/Sink node.name=monolith_bench_in node.description="Monolith bench input" audio.position=[ MONO ] priority.session=0 priority.driver=0' \
    --playback-props 'media.class=Audio/Source node.name=monolith_bench_src node.description="Monolith bench mic" audio.position=[ MONO ] priority.session=0 priority.driver=0' \
    >"$TMP/sink.log" 2>&1 &
pids+=($!)
node_up() { local i=0; while [ $i -lt 50 ]; do pw-cli ls Node 2>/dev/null | grep -q "node.name = \"$1\"" && return 0; i=$((i + 1)); sleep 0.1; done; return 1; }
node_up monolith_bench_src || { echo "the test microphone did not start"; cat "$TMP/sink.log"; exit 1; }

tick=$(getconf CLK_TCK)
cpu_of() { awk '{ print $14 + $15 }' "/proc/$1/stat" 2>/dev/null || echo 0; }
run() {   # run <id>: plays the clip through the chain, records Monolith Mic, prints the score line
    local id=$1 line conf env pid t0 c0 c1 t1 rss
    line=$(sed -n "s/^.*RESULT conf_$id=//p" "$h/log" | tail -n 1)
    [ -z "$line" ] || [ "$line" = missing ] && { printf '%-16s not installed\n' "$id"; return; }
    [ "$line" = broken ] && { printf '%-16s installed but does not load (Settings shows why)\n' "$id"; return; }
    conf=$(printf '%s' "${line%% *}" | base64 -d)
    env=$(printf '%s' "${line#* }" | base64 -d 2>/dev/null)
    printf '%s\n' "$conf" | sed 's/monolith_mic/monolith_bench_mic/g' >"$TMP/$id.conf"
    ( [ -n "$env" ] && while IFS= read -r e; do export "${e?}"; done <<<"$env"; exec pipewire -c "$TMP/$id.conf" ) >"$TMP/$id.log" 2>&1 &
    pid=$!
    node_up monolith_bench_mic || { printf '%-16s did not start: %s\n' "$id" "$(grep -m2 -E '\]\[E|error' "$TMP/$id.log" | tr '\n' ' ')"; kill $pid 2>/dev/null; wait $pid 2>/dev/null; return; }
    # one stereo stream, so both sides are sample-aligned: left the mic as the chain gets it, right Monolith Mic
    pw-record --target 0 --channels 2 --rate 48000 -P '{ node.name = "monolith_bench_rec" }' "$TMP/$id.wav" 2>/dev/null &
    local rec=$! a b
    node_up monolith_bench_rec
    a=$(pw-link -o 2>/dev/null | grep -m1 '^monolith_bench_src:') b=$(pw-link -o 2>/dev/null | grep -m1 '^monolith_bench_mic:')
    local i=0 ins=()
    while [ $i -lt 50 ]; do
        mapfile -t ins < <(pw-link -i 2>/dev/null | grep '^monolith_bench_rec:' | sort)
        [ ${#ins[@]} -ge 2 ] && break
        i=$((i + 1)); sleep 0.1
    done
    if [ -z "$a" ] || [ -z "$b" ] || [ ${#ins[@]} -lt 2 ] || ! pw-link "$a" "${ins[0]}" || ! pw-link "$b" "${ins[1]}"; then
        printf '%-16s cannot link the recorder (%s / %s / %s)\n' "$id" "$a" "$b" "${ins[*]}"; kill $rec $pid 2>/dev/null; wait $rec $pid 2>/dev/null; return
    fi
    sleep 0.5
    c0=$(cpu_of $pid) t0=$(date +%s.%N)
    pw-cat --playback --target monolith_bench_in "$TMP/clip/input.wav" 2>/dev/null
    c1=$(cpu_of $pid) t1=$(date +%s.%N)
    rss=$(awk '/VmRSS/ { print int($2 / 1024) }' "/proc/$pid/status" 2>/dev/null)
    sleep 1
    kill $rec 2>/dev/null; wait $rec 2>/dev/null
    kill $pid 2>/dev/null; wait $pid 2>/dev/null
    local cpu; cpu=$(awk -v a="$c0" -v b="$c1" -v s="$t0" -v e="$t1" -v t="$tick" 'BEGIN { printf "%.1f", (b - a) / t / (e - s) * 100 }')
    local sc; sc=$(python3 -I "$ROOT/tests/micnoise_bench.py" score "$TMP/clip" "$TMP/$id.wav" ${base_ms:+"$base_ms"})
    printf '%-16s cpu=%s%% rss=%sMB %s\n' "$id" "$cpu" "${rss:-?}" "$sc"
    [ "$id" = baseline ] && base_ms=$(printf '%s' "$sc" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["chain_ms"])')
}

echo "== engines (cpu: % of one core for the chain's process; reduction: dB less noise; si_sdr_gain: dB, higher is better)"
base_ms=""
run baseline
for id in ${ENGINES:-rnnoise deepfilter deepfilterplus dpdfnet altdenoiser webrtc speex noiserepellent}; do run "$id"; done

# the bench must leave the defaults as it found them
[ "$(pactl get-default-source 2>/dev/null)" = "$src_before" ] || { echo "default source changed; restoring $src_before"; pactl set-default-source "$src_before"; }
[ "$(pactl get-default-sink 2>/dev/null)" = "$sink_before" ] || { echo "default sink changed; restoring $sink_before"; pactl set-default-sink "$sink_before"; }
