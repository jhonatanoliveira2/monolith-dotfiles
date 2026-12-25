pragma Singleton
import QtQuick
import "../core"
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Desktop-level controls: Hyprland runtime options (through the Lua API), GTK dark mode and session actions.
// `hyprctl keyword` does not work with the Lua config parser: options are written with `hyprctl eval "hl.config{…}"`
// and read back with one batched `hyprctl getoption` call.
// Persistence: Settings.json (re-applied when the shell starts / Hyprland reloads) and
// ~/.config/hypr/generated/settings.lua, which hyprland.lua loads last so the choices hold even without the shell.
Singleton {
    id: root

    // key -> { opt: getoption name, type, min/max (numbers) or choices (strings) }
    // The Lua path is the same name with "." instead of ":". Values outside the range are clamped.
    readonly property var options: ({
        // general
        gapsIn: { opt: "general:gaps_in", type: "int", min: 0, max: 40 },
        gapsOut: { opt: "general:gaps_out", type: "int", min: 0, max: 80 },
        borderSize: { opt: "general:border_size", type: "int", min: 0, max: 10 },
        layout: { opt: "general:layout", type: "str", choices: ["dwindle", "master", "scrolling"] },
        resizeOnBorder: { opt: "general:resize_on_border", type: "bool" },
        allowTearing: { opt: "general:allow_tearing", type: "bool" },
        snap: { opt: "general:snap:enabled", type: "bool" },
        // decoration
        rounding: { opt: "decoration:rounding", type: "int", min: 0, max: 30 },
        roundingPower: { opt: "decoration:rounding_power", type: "float", min: 1, max: 10 },
        activeOpacity: { opt: "decoration:active_opacity", type: "float", min: 0.1, max: 1 },
        inactiveOpacity: { opt: "decoration:inactive_opacity", type: "float", min: 0.1, max: 1 },
        dimInactive: { opt: "decoration:dim_inactive", type: "bool" },
        dimStrength: { opt: "decoration:dim_strength", type: "float", min: 0, max: 1 },
        // blur
        blur: { opt: "decoration:blur:enabled", type: "bool" },
        blurSize: { opt: "decoration:blur:size", type: "int", min: 1, max: 20 },
        blurPasses: { opt: "decoration:blur:passes", type: "int", min: 1, max: 6 },
        blurNoise: { opt: "decoration:blur:noise", type: "float", min: 0, max: 0.2 },
        blurVibrancy: { opt: "decoration:blur:vibrancy", type: "float", min: 0, max: 1 },
        blurXray: { opt: "decoration:blur:xray", type: "bool" },
        blurPopups: { opt: "decoration:blur:popups", type: "bool" },
        // shadow
        shadow: { opt: "decoration:shadow:enabled", type: "bool" },
        shadowRange: { opt: "decoration:shadow:range", type: "int", min: 0, max: 50 },
        shadowPower: { opt: "decoration:shadow:render_power", type: "int", min: 1, max: 4 },
        shadowSharp: { opt: "decoration:shadow:sharp", type: "bool" },
        // wobble (Hyprland 0.57+: spring deformation while moving / resizing windows)
        wobble: { opt: "decoration:wobble:enabled", type: "bool" },
        wobbleIntensity: { opt: "decoration:wobble:intensity", type: "float", min: 0, max: 2 },
        wobbleStiffness: { opt: "decoration:wobble:stiffness", type: "float", min: 1, max: 1000 },
        wobbleDamping: { opt: "decoration:wobble:damping", type: "float", min: 0, max: 100 },
        wobbleMass: { opt: "decoration:wobble:mass", type: "float", min: 0.1, max: 10 },
        wobbleMesh: { opt: "decoration:wobble:mesh", type: "int", min: 2, max: 32 },
        // animations
        animations: { opt: "animations:enabled", type: "bool" },
        wsWrap: { opt: "animations:workspace_wraparound", type: "bool" },
        // layouts
        preserveSplit: { opt: "dwindle:preserve_split", type: "bool" },
        smartSplit: { opt: "dwindle:smart_split", type: "bool" },
        mfact: { opt: "master:mfact", type: "float", min: 0.1, max: 0.9 },
        newStatus: { opt: "master:new_status", type: "str", choices: ["master", "slave", "inherit"] },
        // behaviour / cursor
        vrr: { opt: "misc:vrr", type: "int", min: 0, max: 3 },
        focusOnActivate: { opt: "misc:focus_on_activate", type: "bool" },
        swallow: { opt: "misc:enable_swallow", type: "bool" },
        middlePaste: { opt: "misc:middle_click_paste", type: "bool" },
        cursorTimeout: { opt: "cursor:inactive_timeout", type: "float", min: 0, max: 30 },
        hideOnKey: { opt: "cursor:hide_on_key_press", type: "bool" },
        noWarps: { opt: "cursor:no_warps", type: "bool" },
        // input
        kbLayout: { opt: "input:kb_layout", type: "str", pattern: /^[a-z]{2,3}(\([a-z0-9_-]+\))?(,[a-z]{2,3}(\([a-z0-9_-]+\))?)*$/ },
        kbVariant: { opt: "input:kb_variant", type: "str", pattern: /^[A-Za-z0-9_-]*(,[A-Za-z0-9_-]*)*$/ },   // one per layout; empty = the layout's own
        followMouse: { opt: "input:follow_mouse", type: "int", min: 0, max: 3 },
        repeatRate: { opt: "input:repeat_rate", type: "int", min: 1, max: 100 },
        repeatDelay: { opt: "input:repeat_delay", type: "int", min: 100, max: 2000 },
        sensitivity: { opt: "input:sensitivity", type: "float", min: -1, max: 1 },
        naturalMouse: { opt: "input:natural_scroll", type: "bool" },
        naturalTouchpad: { opt: "input:touchpad:natural_scroll", type: "bool" },
        tapToClick: { opt: "input:touchpad:tap-to-click", type: "bool" },
        tpDisableTyping: { opt: "input:touchpad:disable_while_typing", type: "bool" },
        tpScrollFactor: { opt: "input:touchpad:scroll_factor", type: "float", min: 0.1, max: 3 },
        tpMiddleEmulation: { opt: "input:touchpad:middle_button_emulation", type: "bool" },
        tpClickfinger: { opt: "input:touchpad:clickfinger_behavior", type: "bool" },
        tpTapDrag: { opt: "input:touchpad:tap-and-drag", type: "bool" },
        tpDragLock: { opt: "input:touchpad:drag_lock", type: "int", min: 0, max: 2 }
    })
    // keys with their own Settings property (-1 = untouched); the rest is stored in Settings.overrides
    readonly property var persisted: ["gapsIn", "gapsOut", "borderSize", "rounding", "animations", "blur", "shadow"]
    property var values: ({})          // key -> number | string (read from Hyprland when a menu opens)
    property bool darkMode: true
    property string lastError: ""
    readonly property string hyprDir: Quickshell.env("HOME") + "/.config/hypr"
    readonly property string generatedFile: hyprDir + "/generated/settings.lua"

    // ── validation ─────────────────────────────────────────────────────────
    // Returns the value coerced to the option's type and range, or undefined when it is not acceptable.
    function validate(key, v) {
        const o = options[key]
        if (!o) return undefined
        if (o.type === "bool") return (v === true || Number(v) !== 0 && v !== false && v !== "false") ? 1 : 0
        if (o.type === "int" || o.type === "float") {
            let n = Number(v)
            if (!isFinite(n)) return undefined
            if (o.type === "int") n = Math.round(n)
            if (o.min !== undefined) n = Math.max(o.min, n)
            if (o.max !== undefined) n = Math.min(o.max, n)
            return o.type === "float" ? Math.round(n * 1000) / 1000 : n
        }
        const s = String(v).trim()
        if (o.choices) return o.choices.indexOf(s) >= 0 ? s : undefined
        if (o.pattern && !o.pattern.test(s)) return undefined
        return s
    }

    // ── Lua helpers ─────────────────────────────────────────────────────────
    function luaValue(type, v) {
        if (type === "bool") return Number(v) !== 0 && v !== false ? "true" : "false"
        if (type === "int") return String(Math.round(Number(v)) || 0)
        if (type === "float") return String(Number(v) || 0)
        return "\"" + String(v).replace(/[^A-Za-z0-9_,.:()+ -]/g, "") + "\""   // keyboard layouts etc.
    }
    // { "general.gaps_in": "4", "input.touchpad.natural_scroll": "true" } -> "{ general = { gaps_in = 4 }, input = { … } }"
    function luaTable(flat, pretty) {
        const tree = {}
        for (const path in flat) {
            const parts = path.split(".")
            let node = tree
            for (let i = 0; i < parts.length - 1; i++) node = node[parts[i]] = node[parts[i]] || {}
            node[parts[parts.length - 1]] = flat[path]
        }
        const key = k => /^[A-Za-z_][A-Za-z0-9_]*$/.test(k) ? k : "[\"" + k + "\"]"
        const ser = (n, ind) => {
            if (typeof n === "string") return n
            const pad = pretty ? "\n" + "    ".repeat(ind + 1) : " "
            const end = pretty ? "\n" + "    ".repeat(ind) : " "
            return "{" + Object.keys(n).map(k => pad + key(k) + " = " + ser(n[k], ind + 1)).join(",") + end + "}"
        }
        return ser(tree, 0)
    }
    function flatOf(entries) {
        const flat = {}
        for (const k in entries) {
            const o = options[k]
            const v = validate(k, entries[k])
            if (o && v !== undefined) flat[o.opt.replace(/:/g, ".")] = luaValue(o.type, v)
        }
        return flat
    }
    function apply(entries) {            // entries: { key: value }
        const flat = flatOf(entries)
        if (!Object.keys(flat).length) return
        // a command still running would swallow this one: it is sent when that one ends
        if (applyProc.running) { queued = Object.assign({}, queued, entries); return }
        applyProc.command = Config.hyprEval.concat(["hl.config(" + luaTable(flat, false) + ")"])
        applyProc.running = true
    }
    property var queued: null

    function parse(j, type) {
        let v = 0
        if (j.int !== undefined) v = j.int
        else if (j.float !== undefined) v = Math.round(j.float * 1000) / 1000
        else if (j.bool !== undefined) v = j.bool ? 1 : 0
        else if (j.css !== undefined) v = parseInt(String(j.css).trim().split(/\s+/)[0], 10) || 0
        else if (j.custom !== undefined) v = parseInt(String(j.custom).split(" ")[0], 10) || 0
        else if (j.str !== undefined) v = j.str === "[[EMPTY]]" ? "" : j.str
        return type === "str" ? String(v) : v
    }

    function refresh() {
        readEarly = applyProc.running
        readProc.running = true
        darkProc.running = true
    }

    function setValue(key, value) {
        const v = validate(key, value)
        if (key === "kbLayout" || key === "kbVariant") return setKeyboard(key, String(value).trim(), v)
        if (v === undefined) { lastError = key + ": " + String(value); return false }
        lastError = ""
        commit({ [key]: v })
        return true
    }
    function commit(e) {                     // in use, remembered across restarts, and written for Hyprland
        values = Object.assign({}, values, e)
        apply(e)
        for (const k in e) if (persisted.indexOf(k) >= 0) Settings[k] = Number(e[k])
        const rest = Object.keys(e).filter(k => persisted.indexOf(k) < 0)
        if (rest.length) Settings.overrides = Object.assign({}, Settings.overrides, ...rest.map(k => ({ [k]: e[k] })))
        writeSoon.restart()
    }
    // Layout and variant are one choice for XKB: a pair that does not exist ("br" + "intl", or "us(intl)" + "intl")
    // gives no keymap at all. So both are written together: a new layout drops the variant of the one it replaces,
    // and a variant replaces the one written in the layout.
    function keyboard(key, v) {
        const oldLayouts = String(values.kbLayout || "").split(",")
        const oldVariants = String(values.kbVariant || "").split(",")
        if (key === "kbVariant") {
            const own = v.split(",")
            const layouts = oldLayouts.map((l, i) => own[i] ? l.replace(/\(.*\)$/, "") : l).join(",")
            return layouts ? { kbLayout: layouts, kbVariant: v } : { kbVariant: v }
        }
        const kept = v.split(",").map((l, i) => l === oldLayouts[i] && l.indexOf("(") < 0 ? oldVariants[i] || "" : "")
        return { kbLayout: v, kbVariant: kept.join(",").replace(/,+$/, "") }
    }
    // What was typed and could not be used, by key: { kbVariant: { text, layout } }. The field keeps showing it, with
    // the reason, until it is corrected; meanwhile the layout runs without a variant (or the layout stays as it was).
    property var kbBad: ({})
    property string kbTyped: ""
    readonly property bool kbChecking: kbCheck.running
    function kbShown(key) { return kbBad[key] ? kbBad[key].text : String(values[key] || "") }
    function kbError(key) {
        const b = kbBad[key]
        return !b ? "" : key === "kbLayout" ? Strings.t("kbNoLayout") : Strings.t("kbNoVariant").replace("%1", b.layout)
    }
    function setKeyboard(key, text, v) {
        if (v === undefined) { kbAnswer(key, text, null, []); return false }
        const e = keyboard(key, v)
        checkKeyboard(key, text, e.kbLayout || String(values.kbLayout || ""), e.kbVariant)
        return true
    }
    // Asks libxkbcommon about each layout and each layout with its variant: Hyprland falls back to plain "us" on a
    // pair that does not exist, and says nothing. Without xkbcli the pair is used as it is. The last line names the
    // question: a check cut short by the next one (typed again at once) is not taken for its answer.
    function checkKeyboard(key, text, layout, variant) {
        const vs = variant.split(","), args = []
        layout.split(",").forEach((l, i) => args.push(l, vs[i] || ""))
        const id = (kbCheck.job ? kbCheck.job.id : 0) + 1
        kbCheck.job = { id: id, key: key, text: text, layout: layout, variant: variant }
        kbCheck.exec(["sh", "-c", 'id=$1; shift; command -v xkbcli >/dev/null || { echo "end $id"; exit 0; }; t() { timeout 5 xkbcli compile-keymap --layout "$1" --variant "$2" >/dev/null 2>&1; }; '
            + 'while [ $# -gt 1 ]; do if t "$1" "$2"; then echo ok; elif [ -n "$2" ] && t "$1" ""; then echo variant; else echo layout; fi; shift 2; done; echo "end $id"', "sh", String(id)].concat(args))
    }
    function kbAnswer(key, text, job, lines) {
        const bad = Object.assign({}, kbBad)
        delete bad[key]
        if (!job || lines.indexOf("layout") >= 0) {
            // not a layout: the one in use stays. Text that cannot be a variant: the layout runs without one
            const layout = String(values.kbLayout || "")
            bad[key] = { text: text, layout: layout }
            kbBad = bad
            if (key === "kbVariant" && String(values.kbVariant || "") !== "") commit({ kbVariant: "" })
            return
        }
        const layouts = job.layout.split(",")
        const wrong = layouts.filter((l, i) => lines[i] === "variant")
        if (wrong.length) bad.kbVariant = { text: text, layout: wrong.join(", ") }
        else delete bad.kbVariant            // a new layout leaves no wrong variant behind
        kbBad = bad
        const e = { kbVariant: job.variant.split(",").map((x, i) => lines[i] === "variant" ? "" : x).join(",").replace(/^,+$/, "") }
        if (job.layout !== "") e.kbLayout = job.layout
        commit(e)
    }
    Process {
        id: kbCheck
        property var job: null
        stdout: StdioCollector { onStreamFinished: {
            const j = kbCheck.job, lines = text.split("\n").filter(l => l)
            if (j && lines.pop() === "end " + j.id) root.kbAnswer(j.key, j.text, j, lines)
        } }
    }
    function toggle(key) { setValue(key, values[key] ? 0 : 1) }
    // Forget a choice: Hyprland's own config takes over again after the reload.
    function resetAll() {
        for (const k of persisted) Settings[k] = -1
        Settings.overrides = ({})
        kbBad = ({})
        writeSoon.restart()
        reloadAfterWrite = true
    }
    property bool reloadAfterWrite: false

    // Everything changed from the menu or the Settings app (-1 = never touched).
    function chosen() {
        const e = {}
        for (const k of persisted) if (Settings[k] !== undefined && Settings[k] >= 0) e[k] = Settings[k]
        const o = Settings.overrides || {}
        for (const k in o) {
            // settings written by older versions used the hyprlang name ("input:kb_layout") as key
            const key = options[k] ? k : Object.keys(options).find(x => options[x].opt === k)
            if (key) e[key] = o[k]
        }
        return e
    }
    function reapply() { apply(chosen()); if (!Settings.touchpadEnabled) applyTouchpad() }


    // Blur behind the shell's surfaces: hypr/modules/window-rules.lua reads generated/shell-blur (0 / 1) when the
    // config loads, so a change writes the flag and reloads Hyprland (Sys then reapplies the Settings choices).
    // At startup the flag is only rewritten (and Hyprland reloaded) when it differs from the setting.
    function setShellBlur(on) { Settings.shellBlur = on; syncBlur() }
    function syncBlur() {
        blurProc.command = ["sh", "-c", "f=\"$1/shell-blur\"; [ \"$(cat \"$f\" 2>/dev/null || echo 1)\" = \"$2\" ] && exit 0; " +
                            "mkdir -p \"$1\" && printf %s \"$2\" > \"$f\" && hyprctl reload >/dev/null", "sh", hyprDir + "/generated", Settings.shellBlur ? "1" : "0"]
        blurProc.running = true
    }
    Process { id: blurProc }

    // Touchpad on / off: per-device config (hl.device) for every touchpad Hyprland reports.
    // Runtime only, like the rest: reapplied at startup and after each reload.
    function setTouchpad(on) { Settings.touchpadEnabled = on; applyTouchpad() }
    function applyTouchpad() { tpList.running = true }
    Process {
        id: tpList
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let mice = []
                try { mice = JSON.parse(text).mice || [] } catch (e) { return }
                const names = mice.map(m => String(m.name)).filter(n => /touchpad|trackpad|glidepoint|synaptics/i.test(n))
                    .map(n => n.replace(/[^A-Za-z0-9:._-]/g, ""))
                if (!names.length) return
                const on = Settings.touchpadEnabled ? "true" : "false"
                tpEval.command = Config.hyprEval.concat([names.map(n => "hl.device({ name = \"" + n + "\", enabled = " + on + " })").join("; ")])
                tpEval.running = true
            }
        }
    }
    Process { id: tpEval }

    // generated/settings.lua: plain hl.config{} with the chosen values (no logic, safe to delete)
    function writeGenerated() {
        const flat = flatOf(chosen())
        const body = "-- Generated by the MONOLITH Settings app (Quickshell). Do not edit: change the values in\n"
            + "-- Settings > Hyprland, or delete this file to go back to your own modules/*.lua.\n"
            + (Object.keys(flat).length ? "hl.config(" + luaTable(flat, true) + ")\n" : "")
        genFile.setText(body)
    }
    Timer { id: writeSoon; interval: 600; onTriggered: mkdirProc.running = true }
    Process {
        id: mkdirProc
        command: ["mkdir", "-p", root.hyprDir + "/generated"]
        onExited: code => {
            if (code !== 0) return
            root.writeGenerated()
            if (root.reloadAfterWrite) { root.reloadAfterWrite = false; root.reloadHyprland() }
        }
    }
    FileView { id: genFile; path: root.generatedFile; blockWrites: true; printErrors: false }

    function setDark(on) {
        darkMode = on
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", on ? "prefer-dark" : "default"])
    }

    function init() {}      // referenced from shell.qml so the singleton (and the overrides) load at startup
    function run(cmd) { Quickshell.execDetached(cmd) }
    function lock() { run(Config.lockCommand) }
    function logout() { run(Config.logoutCommand) }
    // locked first, and only then asleep (hypr/scripts/sleep.sh)
    function suspend() { run(Config.sleepCommand.concat(["suspend"])) }
    function hibernate() { run(Config.sleepCommand.concat(["hibernate"])) }
    function reboot() { run(["systemctl", "reboot"]) }
    function poweroff() { run(["systemctl", "poweroff"]) }
    function reloadHyprland() { run(["hyprctl", "reload"]) }

    Connections {
        target: Settings
        function onLoadedOnce() {
            root.syncBlur(); root.reapply()
            const c = root.chosen()
            if (Object.keys(c).length) writeSoon.restart()
            // a pair saved before it was checked, or a file edited by hand
            if (c.kbLayout && c.kbVariant) root.checkKeyboard("kbVariant", c.kbVariant, c.kbLayout, c.kbVariant)
        }
    }
    // `hyprctl reload` re-runs hyprland.lua and drops runtime changes: put the menu's choices back.
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "configreloaded") reapplySoon.restart() }
    }
    Timer { id: reapplySoon; interval: 200; onTriggered: { root.reapply(); root.refresh() } }

    Process {
        id: applyProc
        stdout: StdioCollector { id: applyOut }
        onExited: code => { const t = applyOut.text.trim(); if (code !== 0 || (t !== "" && t !== "ok")) root.lastError = t || ("hyprctl " + code); Qt.callLater(root.applied) }
    }
    // What a page read while the choices were still being applied (the Settings opened as the shell starts) is old
    function applied() {
        const q = queued
        queued = null
        if (q) apply(q)
        else if (readEarly) refresh()
    }
    property bool readEarly: false

    // every option in one process: hyprctl --batch "j/getoption a; j/getoption b; …"
    Process {
        id: readProc
        command: ["hyprctl", "--batch", Object.keys(root.options).map(k => "j/getoption " + root.options[k].opt).join(";")]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = Object.assign({}, root.values)
                for (const m of text.match(/\{[^{}]*\}/g) || []) {
                    let j
                    try { j = JSON.parse(m) } catch (e) { continue }
                    for (const k in root.options) if (root.options[k].opt === j.option) v[k] = root.parse(j, root.options[k].type)
                }
                root.values = v
            }
        }
    }

    Process {
        id: darkProc
        command: ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"]
        stdout: StdioCollector { onStreamFinished: root.darkMode = text.indexOf("dark") >= 0 }
    }
}
