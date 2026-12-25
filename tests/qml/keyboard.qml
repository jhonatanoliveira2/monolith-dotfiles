import QtQuick
import Quickshell
import "core"
import "services"
import "settings"

// Harness for tests/test-shell.sh: the keyboard layout and variant of Settings > Input. The two are one choice for
// XKB ("br" with the variant "intl" does not compile, and neither does "us(intl)" with "intl"), so changing one
// keeps the other valid, and both are saved together. A name that does not exist (a stub xkbcli knows a few) is
// refused with a reason, and the layout runs without a variant until it is corrected.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function entry(id) { return Registry.entries.find(e => e.id === id) }
    // name, layout and variant in use, the field written as the Settings page does, the text
    readonly property var cases: [
        ["set", "us", "", "kbVariant", " intl "],
        ["clear", "us", "intl", "kbVariant", ""],
        ["mixedCase", "ie", "", "kbVariant", "CloGaelach"],
        ["otherLayout", "us", "intl", "kbLayout", "br"],
        ["sameLayout", "us", "intl", "kbLayout", "us"],
        ["addLayout", "us", "intl", "kbLayout", "us,br"],
        ["secondLayout", "us,br", ",abnt2", "kbLayout", "de,br"],
        ["inLayout", "us", "intl", "kbLayout", "us(intl)"],
        ["overLayout", "us(intl),br", "", "kbVariant", "altgr-intl"],
        ["clearInLayout", "us(intl)", "", "kbVariant", ""],
        ["noVariant", "br", "", "kbVariant", "intl"],
        ["noVariantAfter", "br", "abnt2", "kbVariant", "nope"],
        ["halfVariant", "us,br", "", "kbVariant", "intl,nope"],
        ["garbage", "us", "intl", "kbVariant", "x\" })"],
        ["corrected", "br", "", "kbVariant", "abnt2"],
        ["noLayout", "us", "intl", "kbLayout", "xx"],
        ["garbageLayout", "us", "intl", "kbLayout", "../us"],
        ["last", "us", "", "kbVariant", "intl"]
    ]
    property int i: -1
    function state() {
        const l = entry("kbLayout"), v = entry("kbVariant")
        return Sys.values.kbLayout + "/" + Sys.values.kbVariant + "|" + l.get() + "/" + v.get() + "|" + l.error() + v.error()
    }

    Component.onCompleted: Sys.init()        // as shell.qml does: a pair already saved is checked when the shell starts
    Timer { interval: 800; running: true; onTriggered: {
        root.r("field", root.entry("kbVariant").page + "/" + root.entry("kbVariant").cat)
        root.r("found", Registry.search("intl").some(e => e.id === "kbVariant"))
        root.r("startup", root.state() + "|" + JSON.stringify(Settings.overrides))
        step.start()
    } }
    Timer {
        id: step; interval: 40; repeat: true
        onTriggered: {
            if (Sys.kbChecking) return
            if (root.i >= 0) root.r(root.cases[root.i][0], root.state())
            if (++root.i >= root.cases.length) {
                stop()
                root.r("saved", Settings.overrides.kbLayout + "/" + Settings.overrides.kbVariant)
                done.start()
                return
            }
            const c = root.cases[root.i]
            Sys.kbBad = ({})
            Sys.values = Object.assign({}, Sys.values, { kbLayout: c[1], kbVariant: c[2] })
            root.entry(c[3]).set(c[4])
        }
    }
    // generated/settings.lua is written 600 ms after the last change
    Timer { id: done; interval: 1500; onTriggered: {
        // typed twice at once: only the second answer counts. Then "Reset changes" forgets the wrong text too
        Sys.kbBad = ({}); Sys.values = Object.assign({}, Sys.values, { kbLayout: "br", kbVariant: "" })
        root.entry("kbVariant").set("nope"); root.entry("kbVariant").set("abnt2")
        twice.start()
    } }
    Timer { id: twice; interval: 400; onTriggered: { root.r("twice", root.state()); root.entry("kbVariant").set("nope"); reset.start() } }
    Timer { id: reset; interval: 400; onTriggered: {
        const before = root.entry("kbVariant").error() !== ""
        Sys.resetAll(); root.r("reset", before + "/" + root.entry("kbVariant").error()); Qt.quit()
    } }
}
