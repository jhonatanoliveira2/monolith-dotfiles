pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// The system's file chooser, for a picture (the profile) or a folder (the wallpapers): zenity (GTK 4 opens it
// through xdg-desktop-portal, so it is the same GTK dialog the browsers get, see
// xdg-desktop-portal/hyprland-portals.conf), else kdialog or yad. One at a time.
Singleton {
    id: root
    property var done: null
    readonly property alias busy: proc.running

    // done(path, error): path is "" when cancelled; error is the message to show ("" = none)
    function picture(title, done) { start("picture", title, "", done) }
    function folder(title, from, done) { start("folder", title, from, done) }
    function start(kind, title, from, done) {
        if (proc.running) return
        root.done = done
        proc.command = ["sh", "-c", `
            f='*.png *.jpg *.jpeg *.webp *.gif *.bmp'; kind="$1"; title="$2"; from="$3"
            case "$from" in "~"*) from="$HOME\${from#\\~}" ;; esac
            [ -d "$from" ] || from="$HOME"
            if command -v zenity >/dev/null 2>&1; then
                [ "$kind" = folder ] && exec zenity --file-selection --directory --title="$title" --filename="\${from%/}/"
                exec zenity --file-selection --title="$title" --file-filter="$title | $f"
            elif command -v kdialog >/dev/null 2>&1; then
                [ "$kind" = folder ] && exec kdialog --title "$title" --getexistingdirectory "$from"
                exec kdialog --getopenfilename "$HOME" "$f"
            elif command -v yad >/dev/null 2>&1; then
                [ "$kind" = folder ] && exec yad --file --directory --title="$title" --filename="\${from%/}/"
                exec yad --file --title="$title" --file-filter="$f"
            else echo "!none"; fi`, "sh", kind, title, from]
        proc.running = true
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.replace(/\n$/, ""), done = root.done
                root.done = null
                if (done) done(out === "!none" ? "" : out, out === "!none" ? Strings.t(proc.command[4] === "folder" ? "fpNoPicker" : "pfNoPicker") : "")
            }
        }
    }
}
