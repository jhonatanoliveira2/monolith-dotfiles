#!/usr/bin/env bash
# Microphone noise suppression plugins (Settings > Microphone, services/MicFx.qml): find, install and remove them.
#
#   micnoise.sh detect           one line per engine found, tab separated: "<id>\t<path>\t<extra>\t<broken>" (broken:
#                                why it cannot load, or empty), then
#                                "pm\t<pacman|nix|other>", "aur\t<yay|paru|>", "cc\t<0|1>" and one "busy\t<app>" line
#                                per other noise suppressor running (HushMic, EasyEffects, NoiseTorch)
#   micnoise.sh install <id>     install the engine (run in a terminal: sudo / the AUR helper ask there)
#   micnoise.sh remove <id>      remove it
#   micnoise.sh build-speex      compile speex_ladspa.c into ~/.local/lib/ladspa (no root)
#
# Engines: rnnoise deepfilter deepfilterplus dpdfnet webrtc speex noiserepellent altdenoiser. Official repositories
# and the projects' own builds only; nothing is downloaded or compiled unless asked.
set -u
here=$(cd "$(dirname "$0")" && pwd)
user=${USER:-$(id -un)}
home=${HOME:-/tmp}
local_ladspa=$home/.local/lib/ladspa
speex_lib=$local_ladspa/libmonolith_speex_ladspa.so
alt_version=1.0.3
alt_url=https://github.com/Altinus/Alt-Denoiser/releases/download/v$alt_version/Alt-Denoiser-linux.zip

ladspa_dirs() {
    local IFS=:
    for d in ${LADSPA_PATH:-} "$local_ladspa" "$home/.ladspa" /usr/lib/ladspa /usr/lib64/ladspa /usr/local/lib/ladspa \
             "$home/.nix-profile/lib/ladspa" "/etc/profiles/per-user/$user/lib/ladspa" /run/current-system/sw/lib/ladspa; do
        [ -n "$d" ] && printf '%s\n' "$d"
    done
}
lv2_dirs() {
    local IFS=:
    for d in ${LV2_PATH:-} "$home/.lv2" /usr/lib/lv2 /usr/lib64/lv2 /usr/local/lib/lv2 \
             "$home/.nix-profile/lib/lv2" "/etc/profiles/per-user/$user/lib/lv2" /run/current-system/sw/lib/lv2; do
        [ -n "$d" ] && printf '%s\n' "$d"
    done
}
find_ladspa() { local d; while read -r d; do [ -f "$d/$1" ] && { printf '%s\n' "$d/$1"; return 0; }; done < <(ladspa_dirs); return 1; }
find_lv2() { local d; while read -r d; do [ -f "$d/$1/manifest.ttl" ] && { printf '%s\n' "$d"; return 0; }; done < <(lv2_dirs); return 1; }
find_webrtc() {
    local pw d
    pw=$(command -v pipewire 2>/dev/null) && pw=$(dirname "$(readlink -f "$pw")")/..
    for d in ${SPA_PLUGIN_DIR:-} /usr/lib/spa-0.2 /usr/lib64/spa-0.2 /usr/lib/x86_64-linux-gnu/spa-0.2 ${pw:+"$pw/lib/spa-0.2"}; do
        [ -f "$d/aec/libspa-aec-webrtc.so" ] && { printf '%s\n' "$d/aec/libspa-aec-webrtc.so"; return 0; }
    done
    return 1
}
pm() { if [ -e /etc/NIXOS ]; then echo nix; elif command -v pacman >/dev/null; then echo pacman; else echo other; fi; }
aur() { for h in yay paru; do command -v "$h" >/dev/null && { echo "$h"; return; }; done; echo ""; }
owner() { command -v pacman >/dev/null && pacman -Qqo "$1" 2>/dev/null | head -n1; }

# why a plugin cannot be loaded ("" when it can): a missing library or symbol would leave the chain running but
# silent (PipeWire keeps the nodes of a plugin it could not instantiate), so such an engine counts as broken
broken() {
    command -v ldd >/dev/null || return 0
    LC_ALL=C ldd -r "$1" 2>&1 | grep -E 'not found|undefined symbol' | sed -E 's/[[:space:]]+\(.*//; s/^[[:space:]]+//' | head -n 2 | paste -sd ';' -
}
# out <id> <path> <extra> [<file to load>]
out() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(broken "${4:-$2}")"; }

detect() {
    local p o prefix models ort
    p=$(find_ladspa librnnoise_ladspa.so) && out rnnoise "$p" ""
    if p=$(find_ladspa libdeep_filter_ladspa.so); then
        # DeepFilterNet Plus keeps the library name and labels: the package tells them apart
        o=$(owner "$p")
        case $o in deepfilternet-plus*) out deepfilterplus "$p" "$o" ;; *) out deepfilter "$p" "$o" ;; esac
    fi
    if p=$(find_ladspa libdpdfnet_ladspa.so); then
        # HushMic's layout: <prefix>/lib/ladspa, <prefix>/share/hushmic/models, <prefix>/lib/hushmic (ONNX Runtime)
        prefix=$(cd "$(dirname "$p")/../.." && pwd)
        models=$prefix/share/hushmic/models ort=""
        for f in "$prefix/lib/hushmic/libonnxruntime.so" "$prefix"/lib/hushmic/libonnxruntime.so.*; do [ -f "$f" ] && { ort=$f; break; }; done
        m=""; for n in dpdfnet8 dpdfnet2; do [ -f "$models/${n}_48khz_hr.onnx" ] && m="$m${m:+,}$n"; done
        out dpdfnet "$p" "$models;$ort;$m"
    fi
    p=$(find_webrtc) && out webrtc "$p" ""
    p=$(find_ladspa libmonolith_speex_ladspa.so) && out speex "$p" ""
    p=$(find_lv2 nrepellent.lv2) && out noiserepellent "$p" "" "$p/nrepellent.lv2/nrepellent-adaptive.so"
    p=$(find_lv2 "Alt Denoiser.lv2") && out altdenoiser "$p" "" "$p/Alt Denoiser.lv2/libAlt Denoiser.so"
    printf 'pm\t%s\n' "$(pm)"
    printf 'aur\t%s\n' "$(aur)"
    { command -v cc >/dev/null || command -v gcc >/dev/null; } && [ -f /usr/include/speex/speex_preprocess.h ] && printf 'cc\t1\n' || printf 'cc\t0\n'
    # other noise suppressors: running one on top of the chain filters the voice twice
    for a in hushmic easyeffects noisetorch; do pgrep -x "$a" >/dev/null 2>&1 && printf 'busy\t%s\n' "$a"; done
    return 0
}

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
need_aur() {
    local h; h=$(aur)
    [ -n "$h" ] || { say "This plugin comes from the AUR and no AUR helper (yay or paru) was found."; return 1; }
    printf '%s\n' "$h"
}
pac_install() { say "sudo pacman -S --needed $*"; sudo pacman -S --needed "$@"; }
pac_remove() {
    local p have=()
    for p in "$@"; do pacman -Q "$p" >/dev/null 2>&1 && have+=("$p"); done
    [ ${#have[@]} -eq 0 ] && { say "Not installed by pacman: $*"; return 0; }
    say "sudo pacman -Rns ${have[*]}"; sudo pacman -Rns "${have[@]}"
}
nix_hint() {
    say "NixOS: plugins come from your configuration, not from this button."
    printf '%s\n' "$1"
    printf 'Then: sudo nixos-rebuild switch (or home-manager switch). See docs/noise-suppression.md.\n'
}

build_speex() {
    local cc src=$here/speex_ladspa.c tmp
    cc=$(command -v cc || command -v gcc) || { say "No C compiler (gcc) found."; return 1; }
    [ -f /usr/include/speex/speex_preprocess.h ] || { say "speexdsp headers not found (/usr/include/speex)."; return 1; }
    mkdir -p "$local_ladspa" || return 1
    tmp=$speex_lib.tmp.$$
    say "$cc -O2 -fPIC -shared $src -lspeexdsp -lm -> $speex_lib"
    "$cc" -O2 -fPIC -shared -o "$tmp" "$src" -lspeexdsp -lm && mv -f "$tmp" "$speex_lib" || { rm -f "$tmp"; return 1; }
    echo "built: $speex_lib"
}

alt_install() {
    local dir=$home/.lv2 cache=${XDG_CACHE_HOME:-$home/.cache}/monolith/alt-denoiser tmp
    mkdir -p "$cache" "$dir" || return 1
    tmp=$(mktemp -d "$cache/x.XXXXXX") || return 1
    say "Downloading Alt-Denoiser $alt_version (official GitHub release, ~125 MB, GPL-3.0)"
    curl -fL --progress-bar -o "$tmp/alt.zip" "$alt_url" || { rm -rf "$tmp"; return 1; }
    mkdir -p "$tmp/x"
    if command -v bsdtar >/dev/null; then bsdtar -xf "$tmp/alt.zip" -C "$tmp/x"
    elif command -v unzip >/dev/null; then unzip -q "$tmp/alt.zip" -d "$tmp/x"
    else python3 -I -m zipfile -e "$tmp/alt.zip" "$tmp/x"; fi || { rm -rf "$tmp"; return 1; }
    local b; b=$(find "$tmp/x" -maxdepth 4 -type d -name 'Alt Denoiser.lv2' | head -n1)
    [ -n "$b" ] && [ -f "$b/manifest.ttl" ] || { say "No LV2 bundle in the archive."; rm -rf "$tmp"; return 1; }
    rm -rf "$dir/Alt Denoiser.lv2" && mv "$b" "$dir/" && chmod -R u+rwX,go+rX "$dir/Alt Denoiser.lv2"
    rm -rf "$tmp"
    echo "installed: $dir/Alt Denoiser.lv2 (only the LV2 bundle is kept)"
}

install() {
    local id=$1 h
    case $(pm) in
        nix)
            case $id in
                rnnoise) nix_hint "programs.monolith.optionalPackages = true;   # brings rnnoise-plugin" ;;
                deepfilter) nix_hint "programs.monolith.micNoise.deepfilternet = true;   # nixpkgs deepfilternet (LADSPA)" ;;
                speex) nix_hint "programs.monolith.micNoise.speex = true;   # builds speex_ladspa.c against speexdsp" ;;
                webrtc) nix_hint "WebRTC comes with PipeWire (services.pipewire.enable); nothing to add." ;;
                altdenoiser) alt_install ;;
                dpdfnet) nix_hint "DPDFNet is not in nixpkgs. HushMic's own flake: github:Fovty/hushmic-nix" ;;
                *) nix_hint "This plugin is not packaged for NixOS in a version PipeWire can drive." ;;
            esac ;;
        pacman)
            case $id in
                rnnoise) pac_install noise-suppression-for-voice ;;
                deepfilter)
                    # DeepFilterNet Plus ships the same file: one or the other
                    pacman -Qq deepfilternet-plus-bin deepfilternet-plus-git 2>/dev/null | grep -q . && pac_remove deepfilternet-plus-bin deepfilternet-plus-git
                    pac_install deepfilternet-ladspa ;;
                deepfilterplus)
                    h=$(need_aur) || return 1
                    pacman -Q deepfilternet-ladspa >/dev/null 2>&1 && pac_remove deepfilternet-ladspa
                    say "$h -S --needed deepfilternet-plus-bin"; "$h" -S --needed deepfilternet-plus-bin ;;
                dpdfnet) h=$(need_aur) || return 1; say "$h -S --needed hushmic-bin"; "$h" -S --needed hushmic-bin ;;
                webrtc) pac_install pipewire-audio ;;
                noiserepellent) pac_install noise-repellent ;;
                speex) { [ -f /usr/include/speex/speex_preprocess.h ] && command -v cc >/dev/null; } || pac_install speexdsp gcc; build_speex ;;
                altdenoiser) alt_install ;;
                *) echo "unknown engine: $id" >&2; return 2 ;;
            esac ;;
        *)
            case $id in
                speex) build_speex ;;
                altdenoiser) alt_install ;;
                *) say "Install it with your distribution's package manager:"
                   printf '  rnnoise: noise-suppression-for-voice   deepfilter: deepfilternet (LADSPA)   dpdfnet: hushmic (hushmic.org)\n  noiserepellent: noise-repellent   webrtc: PipeWire built with webrtc-audio-processing\n' ;;
            esac ;;
    esac
}

remove() {
    local id=$1
    case $id in
        speex) rm -f "$speex_lib" && echo "removed: $speex_lib"; return ;;
        altdenoiser) rm -rf "$home/.lv2/Alt Denoiser.lv2" && echo "removed: $home/.lv2/Alt Denoiser.lv2"; return ;;
        webrtc) say "WebRTC is part of PipeWire (pipewire-audio) and is not removed from here."; return ;;
    esac
    [ "$(pm)" = pacman ] || { say "Remove it with your package manager (or from your NixOS configuration)."; return; }
    case $id in
        rnnoise) pac_remove noise-suppression-for-voice ;;
        deepfilter) pac_remove deepfilternet-ladspa ;;
        deepfilterplus) pac_remove deepfilternet-plus-bin deepfilternet-plus-git ;;
        dpdfnet) pac_remove hushmic-bin hushmic ;;
        noiserepellent) pac_remove noise-repellent ;;
        *) echo "unknown engine: $id" >&2; return 2 ;;
    esac
}

case ${1:-} in
    detect) detect ;;
    install) install "${2:?engine}" ;;
    remove) remove "${2:?engine}" ;;
    build-speex) build_speex ;;
    *) echo "usage: $0 detect | install <engine> | remove <engine> | build-speex" >&2; exit 2 ;;
esac
