#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034  # variables are shared with the scripts that source this file
# default-apps.sh - which app opens each kind of file (install.sh asks before writing ~/.config/mimeapps.list).
# The types are the ones of nix/default-apps.nix (a test compares the two); the names are Arch's own: LibreOffice
# installs libreoffice-writer.desktop there. Web links are left to the browsers, which ask by themselves.

DA_GROUPS=(images videos audio pdf writer calc impress folders text)
declare -gA DA_APP=(
    [images]=org.gnome.Loupe.desktop [videos]=mpv.desktop [audio]=mpv.desktop [pdf]=org.gnome.Papers.desktop
    [writer]=libreoffice-writer.desktop [calc]=libreoffice-calc.desktop [impress]=libreoffice-impress.desktop
    [folders]=org.gnome.Nautilus.desktop [text]=monolith-micro.desktop
)
declare -gA DA_NAME=(
    [images]=Loupe [videos]=mpv [audio]=mpv [pdf]=Papers [writer]=LibreOffice [calc]=LibreOffice
    [impress]=LibreOffice [folders]=Nautilus [text]=micro
)
declare -gA DA_TYPES=(
    [images]="image/png image/jpeg image/gif image/webp image/bmp image/tiff image/svg+xml image/avif image/heic
        image/heif image/jxl image/x-icon image/vnd.microsoft.icon image/x-tga image/x-portable-pixmap
        image/x-portable-graymap image/x-portable-bitmap image/x-portable-anymap image/x-exr image/x-qoi"
    [videos]="video/mp4 video/x-matroska video/webm video/quicktime video/x-msvideo video/x-flv video/x-ms-wmv
        video/mpeg video/ogg video/3gpp video/3gpp2 video/mp2t video/x-m4v video/x-ogm+ogg video/vnd.avi"
    [audio]="audio/mpeg audio/mp4 audio/x-m4a audio/aac audio/flac audio/x-flac audio/ogg audio/x-vorbis+ogg audio/opus
        audio/x-opus+ogg audio/wav audio/x-wav audio/webm audio/x-matroska audio/x-ms-wma audio/x-aiff audio/x-ape
        audio/x-mpegurl audio/x-scpls"
    [pdf]="application/pdf application/x-pdf application/x-bzpdf application/x-gzpdf application/x-xzpdf
        application/postscript application/x-cbz application/vnd.comicbook+zip application/x-cbr
        application/vnd.comicbook-rar image/vnd.djvu image/vnd.djvu+multipage"
    [writer]="application/vnd.oasis.opendocument.text application/vnd.oasis.opendocument.text-template
        application/msword application/vnd.openxmlformats-officedocument.wordprocessingml.document
        application/vnd.openxmlformats-officedocument.wordprocessingml.template application/rtf text/rtf"
    [calc]="application/vnd.oasis.opendocument.spreadsheet application/vnd.oasis.opendocument.spreadsheet-template
        application/vnd.ms-excel application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
        application/vnd.openxmlformats-officedocument.spreadsheetml.template text/csv"
    [impress]="application/vnd.oasis.opendocument.presentation application/vnd.oasis.opendocument.presentation-template
        application/vnd.ms-powerpoint application/vnd.openxmlformats-officedocument.presentationml.presentation
        application/vnd.openxmlformats-officedocument.presentationml.slideshow
        application/vnd.openxmlformats-officedocument.presentationml.template"
    [folders]="inode/directory"
    [text]="text/plain text/markdown text/x-markdown text/x-log text/x-shellscript application/x-shellscript
        application/x-fishscript application/json application/yaml application/x-yaml application/toml
        application/x-zerosize application/xml text/css text/x-python text/x-c text/x-csrc text/x-chdr text/x-c++
        text/x-c++src text/x-c++hdr text/x-java text/x-diff text/x-makefile text/x-sql text/x-perl text/x-tex
        text/x-tcl text/x-pascal text/x-dsrc text/x-moc application/x-php"
)

# da_terminal <home>: the session's terminal (hypr/modules/programs.lua and its override), ghostty by default
da_terminal() {
    local home=$1 f name="" v
    for f in "$home/.config/hypr/modules/programs.lua" "$home/.config/monolith/programs.lua"; do
        [[ -r $f ]] || continue
        # terminal = "x" on its own line, after `local`, or inside a table on one line; either quote; not in a comment
        v=$(sed -E 's/--.*//' "$f" |
            sed -nE "s/^(.*[{,;[:space:]])?terminal[[:space:]]*=[[:space:]]*[\"']([A-Za-z0-9._\/+-]+)[\"'].*/\2/p" | tail -n1)
        [[ -z $v ]] || name=$v
    done
    printf '%s\n' "${name:-ghostty}"
}

# da_installed <desktop id> <home>: is there such an app?
da_installed() {
    local d
    local -a dirs
    IFS=: read -r -a dirs <<<"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for d in "$2/.local/share" "${dirs[@]}"; do [[ -n $d && -f $d/applications/$1 ]] && return 0; done
    return 1
}

# da_chosen <home>: the types that already have a default app, one per line
da_chosen() {
    local f
    for f in "$1"/.config/mimeapps.list "$1"/.config/*-mimeapps.list "$1"/.local/share/applications/mimeapps.list; do
        [[ -f $f ]] || continue
        awk '/^[[:space:]]*\[/ { on = ($0 ~ /^[[:space:]]*\[Default Applications\]/); next }
             on && /=/ && !/^[[:space:]]*#/ { sub(/[[:space:]]*=.*/, ""); sub(/^[[:space:]]+/, ""); print }' "$f" || return 1
    done
}

# da_plan <home>: fills DA_NEW ("type=app") with the types that have no choice and whose app is installed, and
# DA_USED with the apps' names. Returns 1 when the user's own lists cannot be read.
da_plan() {
    local home=$1 g t list
    local -A chosen=() used=()
    DA_NEW=() DA_USED=() DA_TERMINAL=$(da_terminal "$home")
    list=$(da_chosen "$home") || return 1
    while IFS= read -r t; do [[ -z $t ]] || chosen[$t]=1; done <<<"$list"
    for g in "${DA_GROUPS[@]}"; do
        if [[ $g == text ]]; then
            command -v micro >/dev/null 2>&1 && command -v "$DA_TERMINAL" >/dev/null 2>&1 || continue
        else
            da_installed "${DA_APP[$g]}" "$home" || continue
        fi
        for t in ${DA_TYPES[$g]}; do
            [[ -z ${chosen[$t]-} ]] || continue
            DA_NEW+=("$t=${DA_APP[$g]}")
            [[ -n ${used[${DA_NAME[$g]}]-} ]] || { used[${DA_NAME[$g]}]=1; DA_USED+=("${DA_NAME[$g]}"); }
        done
    done
    return 0
}

# da_merge <mimeapps.list>: prints the list with DA_NEW added under [Default Applications]; the rest stays as it is
da_merge() {
    local new
    new=$(printf '%s\n' "${DA_NEW[@]}")
    if [[ -f $1 ]]; then
        DA_ADD=$new awk '
            { print }
            !done && /^[[:space:]]*\[Default Applications\]/ { print ENVIRON["DA_ADD"]; done = 1 }
            END { if (!done) { if (NR) print ""; print "[Default Applications]"; print ENVIRON["DA_ADD"] } }' "$1"
    else
        printf '[Default Applications]\n%s\n' "$new"
    fi
}

# da_micro_entry: micro inside the session's terminal. Its own entry instead of micro.desktop (Terminal=true), so
# it does not depend on the desktop knowing the terminal; hidden from the launcher (as in nix/modules/home.nix)
da_micro_entry() {
    printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Micro' 'GenericName=Text Editor' \
        'Comment=Edit text files and scripts in micro, in the terminal' "Exec=$DA_TERMINAL -e micro %F" 'Icon=micro' \
        'Terminal=false' 'NoDisplay=true' 'Categories=Utility;TextEditor;' \
        'MimeType=text/plain;text/x-shellscript;application/x-shellscript;'
}
