import QtQuick
import Quickshell
import "core"
import "services"
import "capture/shot.js" as Shot

// Harness for tests/test-shell.sh: the screenshot helpers (capture/shot.js), the folders and the recording state
// of services/Capture.qml, and the crop the overlay makes (an Image limited to the selection, grabbed at its own
// size: MONOLITH_TEST_FRAME is cropped at 3,2 5x4 into MONOLITH_TEST_CROP). Prints "RESULT key=value" and quits.
ShellRoot {
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    Component.onCompleted: {
        Capture.busy                                   // instantiate the service now (folders, recording state)
        const d = new Date(2026, 11, 8, 9, 5, 7)
        r("nameDefault", Shot.fileName("", d, "png")); r("nameF", Shot.fileName("shot_%F_%T", d, "png"))
        r("nameSlash", Shot.fileName("../%Y/x", d, "png")); r("nameEmpty", Shot.fileName("   ", d, ""))
        r("nameLit", Shot.fileName("a%%b%q", d, "mp4"))
        const ud = 'XDG_DESKTOP_DIR="$HOME/Desktop"\nXDG_PICTURES_DIR="$HOME/Imagens"\nXDG_VIDEOS_DIR="$HOME"\n'
        r("udPictures", Shot.userDir(ud, "PICTURES", "/h")); r("udVideos", Shot.userDir(ud, "VIDEOS", "/h")); r("udMusic", Shot.userDir(ud, "MUSIC", "/h"))
        r("home1", Shot.expandHome("~/Shots/", "/h")); r("home2", Shot.expandHome("$HOME/x", "/h")); r("home3", Shot.expandHome("/abs/p", "/h")); r("home4", Shot.expandHome("Shots", "/h") + "|" + Shot.expandHome(" ", "/h"))
        r("args1", Shot.recArgs({ audio: "both", fps: 60, quality: "ultra", cursor: true, codec: "hevc" }).join(" "))
        r("args2", Shot.recArgs({ audio: "none", fps: 30, quality: "bogus", cursor: false, codec: "auto" }).join(" "))
        r("args3", Shot.recArgs({ audio: "mic", fps: 0, quality: "high", cursor: true, codec: "av1" }).join(" "))
        const mon = { name: "DP-1", x: 1920, y: 0, width: 2560, height: 1440, scale: 1.25, transform: 0, activeWorkspace: { id: 2 }, specialWorkspace: { id: 0 } }
        const box = Shot.monitorBox(mon)
        r("box", [box.x, box.y, box.width, box.height].join(","))
        r("boxTurned", Shot.monitorBox({ x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 1 }).width)
        const clients = [
            { at: [1930, 10], size: [900, 1200], workspace: { id: 2 }, floating: false, focusHistoryID: 1, "class": "tiled-old", title: "a" },
            { at: [2900, 10], size: [1000, 1100], workspace: { id: 2 }, floating: false, focusHistoryID: 0, "class": "tiled-new", title: "b" },
            { at: [2400, 300], size: [600, 400], workspace: { id: 2 }, floating: true, focusHistoryID: 2, "class": "float", title: "c" },
            { at: [2000, 100], size: [300, 300], workspace: { id: 3 }, floating: false, focusHistoryID: 3, "class": "other-ws", title: "d" },
            { at: [3500, 900], size: [800, 400], workspace: { id: 2 }, floating: true, hidden: true, "class": "hidden", title: "e" }
        ]
        const wins = Shot.windowsOn(clients, mon)
        r("wins", wins.map(w => w.cls).join(","))
        r("winClip", [wins[2].x, wins[2].y, wins[2].width, wins[2].height].join(","))
        r("hitFloat", (Shot.hitWindow(wins, 600, 400) || {}).cls); r("hitNone", Shot.hitWindow(wins, 5, 1200))
        const lay = Shot.parseLayout(JSON.stringify([mon]) + "\n@@\n" + JSON.stringify(clients), "DP-1")
        r("layout", lay.monitor.name + ":" + lay.clients.length); r("layoutBad", Shot.parseLayout("garbage", "DP-1").monitor)
        const c = Shot.cropPixels({ x: 10.2, y: 5, width: 100.4, height: 3000 }, 1.25, 2560, 1440)
        r("crop", [c.x, c.y, c.width, c.height].join(","))
        r("grim", Shot.grimGeometry({ x: 10, y: 20, width: 300.4, height: 200 }, 1920, 0))
        r("gsr", Shot.gsrRegion({ x: 10, y: 20, width: 300, height: 200 }, 1920, 0))
        r("rect", JSON.stringify(Shot.rectFrom(50, 40, 10, 5))); r("clampOut", Shot.clampRect({ x: -50, y: -50, width: 20, height: 20 }, 100, 100).width)
        r("hex", Shot.hex(255, 8, 170.6)); r("dur", Shot.duration(65) + "|" + Shot.duration(3725) + "|" + Shot.duration(-3))
        r("next", Shot.nextIndex(0, 4, -1) + "," + Shot.nextIndex(3, 4, 1))
    }

    // the overlay's crop: an Image limited to the selection, grabbed at its own size
    FloatingWindow {
        visible: Quickshell.env("MONOLITH_TEST_FRAME") !== ""
        implicitWidth: 64; implicitHeight: 64
        color: "black"
        Item {
            id: cropper
            width: 5; height: 4
            Image {
                id: ci
                width: 5; height: 4
                smooth: false
                cache: false
                sourceClipRect: Qt.rect(3, 2, 5, 4)
                source: Quickshell.env("MONOLITH_TEST_FRAME") ? "file://" + Quickshell.env("MONOLITH_TEST_FRAME") : ""
                onStatusChanged: if (status === Image.Ready) grabLater.start()
            }
        }
        Timer {
            id: grabLater
            interval: 200
            onTriggered: cropper.grabToImage(res => r("cropSaved", res.saveToFile(Quickshell.env("MONOLITH_TEST_CROP"))), Qt.size(5, 4))
        }
    }

    Timer {
        interval: 2500; running: true
        onTriggered: {
            r("pictures", Capture.picturesDir); r("videos", Capture.videosDir)
            // the --kind monolith-shots gets: a window picked is "window" even when it fills the monitor
            const kindOf = a => a[a.indexOf("--kind") + 1], rr = { x: 0, y: 0, width: 100, height: 100 }
            const m0 = Capture.mode
            Capture.mode = 1
            r("kinds", [kindOf(Capture.pickArgs(rr, true, "0xa", "")), kindOf(Capture.pickArgs(rr, false, "0xa", "")),
                        kindOf(Capture.pickArgs(rr, true, "", ""))].join(","))
            Capture.mode = 0
            r("kindsRegion", [kindOf(Capture.pickArgs(rr, false, "", "")), kindOf(Capture.pickArgs(rr, true, "", ""))].join(","))
            Capture.mode = m0
            r("recording", Capture.recording); r("recFile", Capture.recFile); r("recSince", Capture.recSince)
            if (Quickshell.env("MONOLITH_TEST_STOP") === "always" || (Quickshell.env("MONOLITH_TEST_STOP") === "1" && Capture.recording)) Capture.stopRecording()
            r("cardKind", Capture.cardKind); r("cardShown", Capture.cardShown); r("cardPath", Capture.cardPath)
            quitSoon.start()
        }
    }
    Timer { id: quitSoon; interval: 800; onTriggered: Qt.quit() }
}
