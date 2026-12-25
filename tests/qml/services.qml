import QtQuick
import Quickshell
import "core"
import "services"

// Harness for tests/test-shell.sh: instantiates every singleton of core/ and services/ (no windows, Qt
// "offscreen" platform), so a QML error in any of them shows up in the log, then runs the action named by
// MONOLITH_TEST and quits:
//   ytm     one YouTube Music API call with a token, against the port in MONOLITH_TEST_PORT
//   vscode  writes the theme colours into the VS Code settings files of this HOME
//   notifs  sends itself 25 short notifications (private session bus) and reports what is still held
//   bt      feeds the pairing agent the prompts bluetoothctl prints and reports how each one was understood
//   nothingfile  writes nothing.json while the shell runs (nothing-theme.sh on) and reports whether the
//                current wallpaper is shown again (Nothing.wallpaperChanged), which the startup read must not do
//   nothingoff   the same when nothing.json is removed (nothing-theme.sh off)
//   micfx   the microphone chain of every noise engine, with and without the equalizer (fake plugin paths): links,
//           inputs / outputs and live controls name existing nodes, WebRTC runs before the filter-chain, a missing
//           plugin is left out, and the unit environment carries the DPDFNet model and LV2_PATH
//   micfxunit  applies a DPDFNet chain through FxChain (stub systemctl / pactl / pipewire): the unit and its environment
//   micfxconf  the pipewire -c file of every installed engine (MicFx.check), base64, for tests/bench-micnoise.sh
ShellRoot {
    id: root
    readonly property string action: Quickshell.env("MONOLITH_TEST") || ""
    readonly property var singletons: [Config, Palettes, Popups, Settings, Strings, Theme, BarTheme, Distro, Nothing,
        Splash, Capture, Clipboard, Audio, BarLayout, Battery, Brightness, Displays, Bt, Media, Net, Notifs, Osd, Profile, FilePicker, QuickMenu, Stats,
        Perf, Lyrics, Weather, Widgets, Sys, Themes, Wallpapers, Binds, MicFx, AudioFx, Jobs]

    property int wallpaperChanges: 0
    Connections { target: Nothing; function onWallpaperChanged() { root.wallpaperChanges++ } }

    Timer {
        interval: 800; running: true
        onTriggered: {
            console.log("RESULT wallpaperAtStart=" + root.wallpaperChanges)
            console.log("RESULT nothing=" + Nothing.available + "/" + Nothing.active + " bar=" + Settings.barPosition + "/" + Settings.barStyle + " lookDone=" + Settings.nothingLookDone + " colours=" + Settings.themeMode)
            console.log("RESULT singletons=" + root.singletons.filter(s => s !== null && s !== undefined).length + "/" + root.singletons.length)
            if (root.action === "ytm") {
                Settings.ytmPort = Number(Quickshell.env("MONOLITH_TEST_PORT"))
                Settings.ytmToken = "s3cret-token"
                Media.ytm("POST", "toggle-play", "")
            } else if (root.action === "vscode") Themes.writeCode()
            else if (root.action === "nothingfile")
                Jobs.run("test", ["sh", "-c", "mkdir -p \"$HOME/.config/monolith\" && printf '{ \"defaults\": { \"enabled\": true } }' >\"$HOME/.config/monolith/nothing.json\""],
                    { timeout: 5000 }, ok => console.log("RESULT written=" + ok))
            else if (root.action === "nothingoff")
                Jobs.run("test", ["rm", "-f", Quickshell.env("HOME") + "/.config/monolith/nothing.json"], { timeout: 5000 }, ok => console.log("RESULT removed=" + ok))
            else if (root.action === "notifs") {
                // 25 notifications that expire after 0.3 s, with a history limited to 10
                Settings.notifHistoryMax = 10
                Jobs.run("test", ["sh", "-c", "for i in $(seq 25); do gdbus call --session --dest org.freedesktop.Notifications "
                    + "--object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify "
                    + "test 0 '' \"n$i\" body '[]' '{}' 300 >/dev/null || exit 1; done"], { timeout: 10000 }, ok => console.log("RESULT sent=" + ok))
            } else if (root.action === "bt") {
                // what `bluetoothctl --agent KeyboardDisplay` prints (BlueZ client/agent.c), fed in pieces as a terminal
                // would deliver it: prompts wait without a line break and come with colour escapes
                const esc = "\x1b[0;94m", off = "\x1b[0m"
                const steps = [
                    ["Agent registered\r\n", null],
                    ["[agent] Confirm pass", null],
                    ["key 123456 (yes/no): ", "confirm:123456"],
                    ["\r\nRequest canceled\r\n", "-"],
                    [esc + "[agent]" + off + " Enter PIN code: ", "pin:"],
                    ["\r\nRequest canceled\r\n[agent] Enter passkey (number in 0-999999): ", "passkey:"],
                    ["\r\nRequest canceled\r\n[agent] Accept pairing (yes/no): ", "authorize:"],
                    ["\r\nRequest canceled\r\n[agent] Authorize service 0000110b-0000-1000-8000-00805f9b34fb (yes/no): ", "service:0000110b-0000-1000-8000-00805f9b34fb"],
                    ["\r\nRequest canceled\r\n[agent] Passkey: 654321\r\n", "display:654321"],
                    ["Request canceled\r\n[agent] PIN code: 0000\r\n", "display:0000"],
                    ["[CHG] Device AA:BB:CC:DD:EE:FF Connected: yes\r\n", "display:0000"]
                ]
                const got = []
                for (const st of steps) {
                    Bt.feed(st[0])
                    const r = Bt.request
                    got.push((r ? r.kind + ":" + r.code : "-") === (st[1] === null ? "-" : st[1]) ? "ok" : "BAD(" + (r ? r.kind + ":" + r.code : "-") + ")")
                }
                console.log("RESULT bt=" + got.join(","))
            } else if (root.action === "micfx") {
                const fake = { rnnoise: "/x/librnnoise_ladspa.so", deepfilter: "/x/libdeep_filter_ladspa.so", deepfilterplus: "/x/libdeep_filter_ladspa.so",
                    dpdfnet: "/p/lib/ladspa/libdpdfnet_ladspa.so", webrtc: "/x/libspa-aec-webrtc.so",
                    speex: "/x/libmonolith_speex_ladspa.so", noiserepellent: "/usr/lib/lv2" }
                const f = {}
                for (const id in fake) f[id] = { path: fake[id], extra: id === "dpdfnet" ? "/p/share/hushmic/models;/p/lib/hushmic/libonnxruntime.so;dpdfnet8,dpdfnet2" : "" }
                MicFx.found = f
                Settings.micNoise = true
                const out = []
                const braces = t => t.split("{").length === t.split("}").length && t.split("[").length === t.split("]").length
                for (const e of MicFx.engines) for (const eq of [false, true]) {
                    Settings.micNoiseEngine = e.id; Settings.micEq = eq
                    const conf = MicFx.config("alsa_input.test"), bad = []
                    if (!braces(conf)) bad.push("braces")
                    if (e.type === "webrtc") {
                        if (conf.indexOf("libpipewire-module-echo-cancel") < 0) bad.push("no-aec")
                        if (conf.indexOf('target.object = "alsa_input.test"') < 0) bad.push("aec-target")
                        if (eq !== (conf.indexOf("libpipewire-module-filter-chain") >= 0)) bad.push("fc")
                        if (eq && conf.indexOf('target.object = "monolith_mic_ns"') < 0) bad.push("stage")
                        if (!eq && conf.indexOf('node.name = "monolith_mic" node.description') < 0) bad.push("source")
                    } else if (conf.indexOf("name = ns ") < 0) bad.push("no-ns")
                    if (e.type !== "webrtc" || eq) {
                        const gr = MicFx.graph(), names = {}
                        for (const m of gr.match(/name = [A-Za-z0-9_]+ /g)) names[m.split(" ")[2]] = true
                        const ends = (gr.match(/"[A-Za-z0-9_]+:[A-Za-z0-9_ ()%]+"/g) || []).map(m => m.slice(1, -1))
                        const ports = { ns: [e.inp, e.out], hp: ["In", "Out"], pass: ["In", "Out"] }
                        for (const x of ends) {
                            const [n, port] = [x.split(":")[0], x.slice(x.indexOf(":") + 1)]
                            if (!names[n]) bad.push("node:" + n)
                            else if ((ports[n] || ["In", "Out"]).indexOf(port) < 0) bad.push("port:" + x)
                        }
                        for (const pp of MicFx.liveParams()) if (!names[pp[0].split(":")[0]]) bad.push("param:" + pp[0])
                        if (e.type !== "webrtc" && Object.keys(MicFx.controls(e.id)).length !== e.params.filter(q => q.ctl).length) bad.push("controls")
                    }
                    const env = MicFx.env().join(" ")
                    if (e.id === "dpdfnet" && env.indexOf("HUSHMIC_MODEL_PATH=/p/share/hushmic/models/dpdfnet8_48khz_hr.onnx") < 0) bad.push("env")
                    if (e.type === "lv2" && env.indexOf("LV2_PATH=" + fake[e.id] + ":") < 0) bad.push("lv2path")
                    out.push(bad.length ? e.id + (eq ? "+eq" : "") + ":BAD(" + bad.join(" ") + ")" : "ok")
                }
                // a plugin that is gone is left out: the equalizer keeps running, the noise node is not there
                Settings.micNoiseEngine = "deepfilter"; Settings.micEq = true
                const gone = Object.assign({}, f); delete gone.deepfilter; MicFx.found = gone
                const missing = !MicFx.noise && MicFx.wanted && MicFx.config("x").indexOf("name = ns ") < 0
                // a plugin that is there but does not load (micnoise.sh: ldd -r) is left out the same way
                Settings.micNoiseEngine = "speex"
                MicFx.found = Object.assign({}, f, { speex: { path: fake.speex, extra: "", broken: "undefined symbol: x" } })
                const broken = MicFx.present("speex") && !MicFx.noise && MicFx.config("x").indexOf("name = ns ") < 0
                MicFx.found = f
                MicFx.setParam("speex", "suppress", 42)
                const kept = MicFx.param("speex", "suppress") === 42 && MicFx.controls("speex")["Noise suppression (dB)"] === -42
                // an engine that is gone (Alt-Denoiser was removed), still saved in settings.json: the first one takes its place
                Settings.micNoiseEngine = "altdenoiser"
                console.log("RESULT micfxGone=" + MicFx.engine + "/" + MicFx.hasEngine)
                console.log("RESULT micfx=" + out.join(",") + " missing=" + missing + " broken=" + broken + " params=" + kept)
            } else if (root.action === "micfxunit") {
                // the real apply path with DPDFNet: tests/test-shell.sh puts stub systemctl / pactl / pipewire on PATH
                MicFx.found = { dpdfnet: { path: "/p/lib/ladspa/libdpdfnet_ladspa.so", extra: "/p/share/hushmic/models;/p/lib/hushmic/libonnxruntime.so;dpdfnet2", broken: "" } }
                MicFx.checked = true
                Settings.micFxSource = "alsa_input.test"
                Settings.micNoiseEngine = "dpdfnet"
                Settings.micNoise = true
                MicFx.schedule()
            } else if (root.action === "micfxconf") {
                MicFx.check()
                micfxconf.start()
            } else if (root.action === "audiofx") {
                // the generated filter graph: every link and live parameter names a node of the graph, the pan
                // never takes the square root of a negative number, and 0 % leaves the sound untouched
                const out = []
                for (const vs of [[0, 0], [100, 100], [30, 70], [100, 0], [0, 100]]) {
                    Settings.audioVirt = vs[0]; Settings.audioSpin = vs[1]; Settings.audioSpinSpeed = 2
                    const gr = AudioFx.graph(), names = {}
                    // (no String.matchAll in Qt's JS engine)
                    for (const m of gr.match(/name = [A-Za-z0-9_]+ label/g)) names[m.split(" ")[2]] = true
                    const ends = gr.match(/"[A-Za-z0-9_]+:[A-Za-z0-9 ]+"/g).map(m => m.slice(1).split(":")[0])
                    const params = AudioFx.params()
                    const k = AudioFx.controls()
                    const bad = ends.filter(n => !names[n]).concat(params.map(p => p[0].split(":")[0]).filter(n => !names[n]))
                    out.push(bad.length === 0 && 1 - k["lfo:Ampl"] > 0.01 && k["lfod:Delay (s)"] <= 8 ? "ok" : "BAD(" + bad.join(" ") + ")")
                }
                Settings.audioVirt = 0; Settings.audioSpin = 0
                const z = AudioFx.controls()
                const flat = z["lfo:Ampl"] === 0 && z["fb:Ampl"] === 0 && z["fb:Offset"] === 0 && ["L", "R"].every(c =>
                    z["nar_" + c + ":Gain 1"] === 1 && z["nar_" + c + ":Gain 2"] === 0 && z["air_" + c + ":Gain"] === 0
                    && z["mix_" + c + ":Gain 1"] === 1 && z["mix_" + c + ":Gain 2"] === 0 && z["mix_" + c + ":Gain 3"] === 0 && z["mix_" + c + ":Gain 4"] === 0)
                console.log("RESULT audiofx=" + out.join(",") + " neutral=" + flat + " structure=" + AudioFx.graph().split("\n").length)
            }
            done.start()
        }
    }
    // micfxconf: one line per installed engine, the chain of the test source $MONOLITH_TEST_SOURCE
    Timer {
        id: micfxconf; interval: 1500
        onTriggered: {
            Settings.micNoise = false; Settings.micEq = false
            const src = Quickshell.env("MONOLITH_TEST_SOURCE") || "monolith_test_in"
            console.log("RESULT conf_baseline=" + Qt.btoa(MicFx.config(src)) + " ")   // a plain copy: the reference latency
            Settings.micNoise = true
            for (const e of MicFx.engines) {
                if (!MicFx.installed(e.id)) { console.log("RESULT conf_" + e.id + "=" + (MicFx.present(e.id) ? "broken" : "missing")); continue }
                Settings.micNoiseEngine = e.id
                console.log("RESULT conf_" + e.id + "=" + Qt.btoa(MicFx.config(src))
                    + " " + Qt.btoa(MicFx.env().join("\n")))
            }
            Qt.quit()
        }
    }
    Timer {
        id: done; running: false; interval: root.action === "micfxconf" ? 15000 : root.action === "micfxunit" ? 4000 : root.action === "notifs" ? 4000 : root.action.indexOf("nothing") === 0 ? 6000 : 1800
        onTriggered: {
            if (root.action.indexOf("nothing") === 0)
                console.log("RESULT nothingfile=" + Nothing.available + "/" + root.wallpaperChanges)
            if (root.action === "notifs")
                console.log("RESULT notifs=history:" + Notifs.count + " popups:" + Notifs.popups.length + " expiry:" + Object.keys(Notifs.expiry).length + " held:" + Object.keys(Notifs.held).length)
            Qt.quit()
        }
    }
}
