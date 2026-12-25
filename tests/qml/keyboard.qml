import QtQuick
import Quickshell
import "core"
import "services"
import "settings"

// Harness for tests/test-shell.sh: the keyboard layout and variant of Settings > Input. The two are one choice for
// XKB ("br" with the variant "intl" does not compile, and neither does "us(intl)" with "intl"), so changing one
// keeps the other valid, and both are saved together.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function entry(id) { return Registry.entries.find(e => e.id === id) }
    // starts from a layout / variant, writes one field as the Settings page does, returns what is left
    function change(layout, variant, field, text) {
        Sys.values = Object.assign({}, Sys.values, { kbLayout: layout, kbVariant: variant })
        const e = entry(field)
        if (!e) return "no field"
        e.set(text)
        return entry("kbLayout").get() + "/" + entry("kbVariant").get()
    }

    Timer {
        interval: 800; running: true
        onTriggered: {
            root.r("field", root.entry("kbVariant") ? root.entry("kbVariant").page + "/" + root.entry("kbVariant").cat : "none")
            root.r("found", Registry.search("intl").some(e => e.id === "kbVariant"))
            root.r("set", root.change("us", "", "kbVariant", " intl "))
            root.r("clear", root.change("us", "intl", "kbVariant", ""))
            root.r("mixedCase", root.change("ie", "", "kbVariant", "CloGaelach"))
            root.r("bad", root.change("us", "intl", "kbVariant", "x\" })"))
            root.r("otherLayout", root.change("us", "intl", "kbLayout", "br"))
            root.r("sameLayout", root.change("us", "intl", "kbLayout", "us"))
            root.r("addLayout", root.change("us", "intl", "kbLayout", "us,br"))
            root.r("secondLayout", root.change("us,br", ",abnt2", "kbLayout", "de,br"))
            root.r("inLayout", root.change("us", "intl", "kbLayout", "us(intl)"))
            root.r("overLayout", root.change("us(intl),br", "", "kbVariant", "altgr-intl"))
            root.r("clearInLayout", root.change("us(intl)", "", "kbVariant", ""))
            root.r("last", root.change("us", "", "kbVariant", "intl"))
            root.r("saved", Settings.overrides.kbLayout + "/" + Settings.overrides.kbVariant)
            done.start()
        }
    }
    // generated/settings.lua is written 600 ms after the last change
    Timer { id: done; interval: 1500; onTriggered: Qt.quit() }
}
