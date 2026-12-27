import QtQuick
import Quickshell
import Quickshell.Io
import "panel.js" as P

// The first of `paths` that the lock screen may open as a picture, as a file:// address ("" = none). A notification or
// a player names these files, so only a regular file is taken (a pipe would hold the image loader for good), and only
// inside the folders where icons, caches and temporary covers live, once every link in the path is resolved. A path
// with a line break is refused: the answer has one path per line.
Scope {
    id: file
    property var paths: []
    property string url: ""
    readonly property var folders: {
        const home = Quickshell.env("HOME") || "", env = (n, d) => Quickshell.env(n) || d
        return ["/usr/share", "/usr/local/share", "/opt", "/nix/store", "/var/lib/flatpak", "/tmp", env("XDG_RUNTIME_DIR", ""),
                env("XDG_CACHE_HOME", home + "/.cache"), env("XDG_DATA_HOME", home + "/.local/share"), home + "/.icons"]
    }
    readonly property string key: paths.join("\n")
    onKeyChanged: look()
    Component.onCompleted: look()
    function look() {
        url = ""
        if (check.running) { check.again = true; return }
        if (key === "") return
        check.asked = key
        check.command = ["sh", "-c", 'nl=$(printf "\\nx"); nl=${nl%x}; for p; do r=$(realpath -e -- "$p" 2>/dev/null) || continue; case $r in *"$nl"*) continue ;; esac; [ -f "$r" ] && [ -r "$r" ] && printf "%s\\n" "$r"; done; exit 0', "sh"].concat(paths)
        check.running = true
    }
    Process {
        id: check
        property bool again: false          // the paths changed while it was looking
        property string asked: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const p = check.asked === file.key ? text.split("\n").find(x => P.inside(x, file.folders)) : ""
                file.url = p ? P.fileUrl(p) : ""
            }
        }
        onExited: if (again) { again = false; Qt.callLater(file.look) }
    }
}
