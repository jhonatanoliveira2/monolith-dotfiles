pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Microphone effects (Settings > Microphone): noise suppression with one engine of `engines` at a time, and a
// 5-band equalizer (PipeWire builtin biquads), run by FxChain in the user unit monolith-micfx. It captures the
// physical mic (Settings.micFxSource) and exposes the virtual source "monolith_mic" (Monolith Mic), the default
// input while the effects are on.
// Engines are LADSPA / LV2 plugins inside the filter-chain, or PipeWire's echo-cancel module (WebRTC) before it.
// scripts/micnoise/micnoise.sh finds, installs and removes them; a missing engine is left out of the chain, so an
// uninstalled plugin never takes the microphone down.
Singleton {
    id: root

    readonly property string tag: "micfx"
    readonly property string nodeName: "monolith_mic"
    readonly property string script: Quickshell.shellPath("scripts/micnoise/micnoise.sh")
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property real maxDb: 12
    readonly property var bands: [
        { label: "bq_lowshelf", freq: 100, q: 0.707 }, { label: "bq_peaking", freq: 300, q: 1.0 },
        { label: "bq_peaking", freq: 1000, q: 1.0 }, { label: "bq_peaking", freq: 3000, q: 1.0 },
        { label: "bq_highshelf", freq: 8000, q: 0.707 }
    ]
    readonly property var presets: ({
        flat: [0, 0, 0, 0, 0], voice: [-3, -1, 0, 3, 2], warm: [3, 1, 0, -1, -2],
        bright: [-2, 0, 1, 3, 4], deep: [6, 3, -1, 1, -2], basscut: [-9, -3, 0, 0, 0]
    })
    // [id, pt, en] in display order
    readonly property var presetList: [["flat", "Plano", "Flat"], ["voice", "Voz", "Voice"], ["warm", "Quente", "Warm"],
        ["bright", "Brilhante", "Bright"], ["deep", "Voz grave", "Deep voice"], ["basscut", "Sem graves", "Bass cut"]]

    // ── noise suppression engines ──
    // kind: ai | dsp      type: ladspa | lv2 | webrtc      inp / out: the plugin's audio ports
    // cpu / latency: measured with tests/bench-micnoise.sh on 27/11/2026 (DPDFNet: the Quality model; Light: 6.7 %) (% of one core of a Ryzen 7 5700X for the
    //   chain's process; the engine's own delay at 48 kHz, quantum 1024, PipeWire's buffering not included);
    //   null: not measured (the plugin could not be run)
    // pkg: what micnoise.sh installs (arch: official repositories; aur: needs yay / paru; nix: nixpkgs attribute)
    // params: key, ctl (the plugin control; absent: restart-only), [pt, en] label, min / max / step / def (shown
    //   value), scale (control = shown x scale), type slider (default) | toggle | choice, restart: true when a
    //   change needs a new chain (environment, WebRTC options)
    readonly property var engines: [
        {
            id: "rnnoise", name: "RNNoise", kind: "ai", type: "ladspa", lib: "librnnoise_ladspa.so", label: "noise_suppressor_mono",
            inp: "Input", out: "Output", format: "LADSPA", license: "GPL-3.0 (plugin), BSD-3-Clause (RNNoise)",
            tech: ["Rede neural recorrente (GRU) leve, da Xiph", "Small recurrent neural network (GRU) by Xiph"],
            desc: ["O mais leve dos motores com IA. Ótimo com ventoinha; deixa passar parte do teclado e apara o fim das palavras.",
                   "The lightest AI engine. Great with fans; lets some typing through and trims word endings."],
            cpu: 1.6, latency: 30, pkg: { arch: "noise-suppression-for-voice", nix: "rnnoise-plugin" },
            params: [
                { key: "vad", ctl: "VAD Threshold (%)", label: ["Limiar de voz", "Voice threshold"], min: 0, max: 95, step: 5, def: 50, suffix: "%" },
                { key: "grace", ctl: "VAD Grace Period (ms)", label: ["Tempo de espera", "Grace period"], min: 0, max: 1000, step: 20, def: 200, suffix: " ms" },
                { key: "retro", ctl: "Retroactive VAD Grace (ms)", label: ["Início retroativo", "Retroactive grace"], min: 0, max: 200, step: 10, def: 0, suffix: " ms" },
                { key: "dry", ctl: "Dry Mix", label: ["Som original", "Dry mix"], min: 0, max: 50, step: 5, def: 0, suffix: "%", scale: 0.01 }
            ]
        },
        {
            id: "deepfilter", name: "DeepFilterNet 3", kind: "ai", type: "ladspa", lib: "libdeep_filter_ladspa.so", label: "deep_filter_mono",
            inp: "Audio In", out: "Audio Out", format: "LADSPA", license: "MIT / Apache-2.0", group: "deepfilter",
            tech: ["Rede neural com filtragem profunda (ERB + deep filtering)", "Neural network with deep filtering (ERB + DF)"],
            desc: ["O melhor equilíbrio nos testes: tira teclado e ventoinha e mantém a voz natural. Usa bem mais CPU.",
                   "The best balance in the tests: removes typing and fans and keeps the voice natural. Uses much more CPU."],
            cpu: 18, latency: 20, pkg: { arch: "deepfilternet-ladspa", nix: "deepfilternet" },
            params: root.dfParams
        },
        {
            id: "deepfilterplus", name: "DeepFilterNet Plus", kind: "ai", type: "ladspa", lib: "libdeep_filter_ladspa.so", label: "deep_filter_mono",
            inp: "Audio In", out: "Audio Out", format: "LADSPA", license: "MIT / Apache-2.0", group: "deepfilter",
            tech: ["DeepFilterNet 3 (fork mantido): processamento sem bloqueio no tempo real", "DeepFilterNet 3 (maintained fork): non-blocking real-time processing"],
            desc: ["O mesmo modelo, com correções para buffers pequenos (sem estalos) e sobrecarga. Substitui o DeepFilterNet 3.",
                   "The same model, fixed for small buffers (no crackling) and overload. Replaces DeepFilterNet 3."],
            cpu: 18, latency: 30, pkg: { aur: "deepfilternet-plus-bin" },
            params: root.dfParams
        },
        {
            id: "dpdfnet", name: "DPDFNet (HushMic)", kind: "ai", type: "ladspa", lib: "libdpdfnet_ladspa.so", label: "dpdfnet_mono",
            inp: "Input", out: "Output", format: "LADSPA + ONNX Runtime", license: "MIT / Apache-2.0 (HushMic), Apache-2.0 (models, Ceva)",
            tech: ["Rede dual-path da linha DeepFilterNet (Ceva), em ONNX Runtime", "Dual-path network of the DeepFilterNet line (Ceva), on ONNX Runtime"],
            desc: ["A redução mais forte: cala a ventoinha. Altera mais a voz e tem a maior latência. O modelo Leve usa metade da CPU.",
                   "The strongest reduction: silences fans. Alters the voice more, highest latency. The Light model uses half the CPU."],
            cpu: 14, latency: 90, pkg: { aur: "hushmic-bin" },
            params: [
                { key: "model", label: ["Modelo", "Model"], type: "choice", restart: true, def: "dpdfnet8",
                  options: [{ v: "dpdfnet8", l: ["Qualidade", "Quality"] }, { v: "dpdfnet2", l: ["Leve", "Light"] }] },
                { key: "atten", ctl: "Attenuation Limit (dB)", label: ["Redução máxima", "Max reduction"], min: 6, max: 100, step: 2, def: 100, suffix: " dB" }
            ]
        },
        {
            id: "altdenoiser", name: "Alt-Denoiser", kind: "ai", type: "lv2", uri: "https://github.com/Altinus/Alt-Denoiser", bundle: "Alt Denoiser.lv2",
            inp: "audio_in_1", out: "audio_out_1", format: "LV2 (JUCE)", license: "GPL-3.0",
            tech: ["DeepFilterNet 3 embutido num plugin JUCE, com reamostragem própria", "DeepFilterNet 3 inside a JUCE plugin, with its own resampling"],
            desc: ["Menos CPU que o DeepFilterNet nativo, mas a voz sai ~7 dB mais baixa. Download de ~125 MB; sem ajustes pelo PipeWire.",
                   "Less CPU than native DeepFilterNet, but the voice comes out ~7 dB quieter. ~125 MB download; no settings through PipeWire."],
            cpu: 8, latency: 70, pkg: { download: "github.com/Altinus/Alt-Denoiser" },
            params: []
        },
        {
            id: "webrtc", name: "WebRTC Audio Processing", kind: "dsp", type: "webrtc",
            format: "PipeWire echo-cancel", license: "BSD-3-Clause",
            tech: ["Supressão espectral do WebRTC, com cancelamento de eco", "WebRTC spectral suppression, with echo cancellation"],
            desc: ["Vem com o PipeWire. Reduz ventoinha e chiado, não o teclado, e cancela o eco das caixas. Mudanças reiniciam a cadeia.",
                   "Comes with PipeWire. Cuts fans and hiss, not typing, and cancels the speakers' echo. Changes restart the chain."],
            cpu: 1.8, latency: 30, pkg: { arch: "pipewire-audio", nix: "pipewire" },
            params: [
                { key: "hpf", label: ["Filtro passa-altas", "High-pass filter"], type: "toggle", def: 1, restart: true },
                { key: "agc", label: ["Ganho automático", "Automatic gain"], type: "toggle", def: 0, restart: true }
            ]
        },
        {
            id: "speex", name: "SpeexDSP", kind: "dsp", type: "ladspa", lib: "libmonolith_speex_ladspa.so", label: "monolith_speex_mono",
            inp: "Input", out: "Output", format: "LADSPA (scripts/micnoise/speex_ladspa.c)", license: "MIT (plugin), BSD-3-Clause (SpeexDSP)",
            tech: ["Pré-processador do Speex: subtração espectral, AGC e dereverberação", "Speex preprocessor: spectral subtraction, AGC and dereverberation"],
            desc: ["Clássico e levíssimo, de efeito suave: tira um pouco do chiado e preserva a voz. Compilado na hora (sem root).",
                   "Classic and very light, a gentle effect: takes some hiss away and keeps the voice. Compiled on request (no root)."],
            cpu: 0.5, latency: 20, pkg: { build: "speexdsp" },
            params: [
                { key: "suppress", ctl: "Noise suppression (dB)", label: ["Redução", "Reduction"], min: 0, max: 60, step: 3, def: 30, suffix: " dB", scale: -1 },
                { key: "dereverb", ctl: "Dereverb", label: ["Reduzir eco da sala", "Reduce room reverb"], type: "toggle", def: 0 },
                { key: "agc", ctl: "AGC", label: ["Ganho automático", "Automatic gain"], type: "toggle", def: 0 },
                { key: "agcLevel", ctl: "AGC level (dBFS)", label: ["Nível do ganho", "Gain target"], min: -30, max: -6, step: 1, def: -18, suffix: " dB", when: "agc" }
            ]
        },
        {
            id: "noiserepellent", name: "Noise Repellent", kind: "dsp", type: "lv2", uri: "https://github.com/lucianodato/noise-repellent#adaptive", bundle: "nrepellent.lv2",
            inp: "input", out: "output", format: "LV2 (libspecbleach)", license: "LGPL-3.0",
            tech: ["Redução espectral adaptativa: aprende o ruído sozinho", "Adaptive spectral reduction: learns the noise by itself"],
            desc: ["Para ruído constante (ventoinha, ar-condicionado). O pacote do Arch (0.2.5) não carrega com a libspecbleach 0.3.1.",
                   "For steady noise (fans, AC). The Arch package (0.2.5) does not load with libspecbleach 0.3.1."],
            cpu: null, latency: null, pkg: { arch: "noise-repellent" },
            params: [
                { key: "reduction", ctl: "reduction", label: ["Redução", "Reduction"], min: 0, max: 20, step: 1, def: 10, suffix: " dB" },
                { key: "offset", ctl: "offset", label: ["Força", "Strength"], min: 0, max: 24, step: 1, def: 2, suffix: " dB" },
                { key: "smoothing", ctl: "smoothing", label: ["Suavização", "Smoothing"], min: 0, max: 100, step: 5, def: 0, suffix: "%" },
                { key: "whitening", ctl: "whitening", label: ["Branqueamento", "Whitening"], min: 0, max: 100, step: 5, def: 0, suffix: "%" }
            ]
        }
    ]
    readonly property var dfParams: [
        { key: "atten", ctl: "Attenuation Limit (dB)", label: ["Redução máxima", "Max reduction"], min: 6, max: 100, step: 2, def: 100, suffix: " dB" },
        { key: "minThresh", ctl: "Min processing threshold (dB)", label: ["Limiar mínimo", "Min threshold"], min: -15, max: 35, step: 1, def: -15, suffix: " dB" },
        { key: "maxErb", ctl: "Max ERB processing threshold (dB)", label: ["Limiar ERB", "ERB threshold"], min: -15, max: 35, step: 1, def: 35, suffix: " dB" },
        { key: "maxDf", ctl: "Max DF processing threshold (dB)", label: ["Limiar DF", "DF threshold"], min: -15, max: 35, step: 1, def: 35, suffix: " dB" },
        { key: "minBuf", ctl: "Min Processing Buffer (frames)", label: ["Buffer mínimo", "Min buffer"], min: 0, max: 10, step: 1, def: 0, suffix: "" },
        { key: "beta", ctl: "Post Filter Beta", label: ["Pós-filtro", "Post filter"], min: 0, max: 50, step: 5, def: 0, suffix: "", scale: 0.001 }
    ]
    // others the Settings page lists as evaluated but not run: why, in one line
    readonly property var unsupported: [
        { name: "DeepFilterNet 2", why: ["O plugin LADSPA só embute o modelo 3; o 2 existe só no Python / CLI, para arquivos.",
                                         "The LADSPA plugin only embeds model 3; model 2 is only in the Python / CLI tools, for files."] },
        { name: "Bertom Denoiser Classic", why: ["Gratuito, mas de código fechado e só VST3 (download por e-mail): precisa de um host de VST3, não é um filtro do PipeWire.",
                                                 "Free but closed source and VST3 only (download by e-mail): it needs a VST3 host, not a PipeWire filter."] },
        { name: "ReaFIR (ReaPlugs)", why: ["Código fechado, só Windows (Wine + yabridge) e o perfil de ruído é capturado pela interface gráfica.",
                                           "Closed source, Windows only (Wine + yabridge) and the noise profile is captured in its GUI."] }
    ]

    // ── state found by micnoise.sh detect ──
    property var found: ({})          // id -> { path, extra, broken }: broken says why the plugin cannot load
    property string pm: ""            // pacman | nix | other
    property string aurHelper: ""
    property bool canBuild: false
    property var busy: []             // other noise suppressors running (hushmic, easyeffects, noisetorch)
    property bool checked: false
    readonly property bool hasRnnoise: !!found.rnnoise
    readonly property string engine: engineInfo(Settings.micNoiseEngine) ? Settings.micNoiseEngine : "rnnoise"
    readonly property var current: engineInfo(engine)
    readonly property bool hasEngine: installed(engine)
    readonly property bool noise: Settings.micNoise && hasEngine
    readonly property bool webrtcOn: noise && current.type === "webrtc"
    readonly property bool wanted: noise || Settings.micEq
    readonly property bool active: chain.active
    readonly property string error: chain.error
    readonly property string target: Settings.micFxSource

    function engineInfo(id) { return engines.find(e => e.id === id) || null }
    function present(id) { return !!found[id] }                        // its files are there
    function installed(id) { return !!found[id] && !found[id].broken }   // ... and it loads: the chain may use it
    function brokenWhy(id) { return found[id] ? found[id].broken : "" }
    // where an engine can come from on this system: "" when it cannot be installed from the Settings page
    function source(id) {
        const e = engineInfo(id)
        if (!e) return ""
        if (e.pkg.build) return canBuild || pm === "pacman" ? "build" : ""
        if (e.pkg.download) return "download"
        if (pm === "pacman") return e.pkg.arch ? "repo" : e.pkg.aur ? (aurHelper !== "" ? "aur" : "") : ""
        if (pm === "nix") return e.pkg.nix ? "nix" : ""
        return ""
    }

    function param(id, key) {
        const e = engineInfo(id), p = e ? e.params.find(q => q.key === key) : null
        if (!p) return 0
        const all = Settings.micNoiseParams || {}
        if (all[id] && all[id][key] !== undefined) return all[id][key]
        return id === "rnnoise" && key === "vad" ? Settings.micNoiseLevel : p.def
    }
    function setParam(id, key, v) {
        const all = JSON.parse(JSON.stringify(Settings.micNoiseParams || {}))
        all[id] = all[id] || {}
        all[id][key] = v
        Settings.micNoiseParams = all
        if (id === "rnnoise" && key === "vad") Settings.micNoiseLevel = v
        console.log("[micfx] " + id + "." + key + " = " + v)
        if (id === engine && Settings.micNoise) schedule()
    }
    function resetParams(id) {
        const all = JSON.parse(JSON.stringify(Settings.micNoiseParams || {}))
        delete all[id]
        Settings.micNoiseParams = all
        if (id === "rnnoise") Settings.micNoiseLevel = 50
        if (id === engine && Settings.micNoise) schedule()
    }
    function setEngine(id) {
        if (!engineInfo(id) || id === Settings.micNoiseEngine) return
        console.log("[micfx] engine -> " + id + (installed(id) ? "" : " (not installed)"))
        Settings.micNoiseEngine = id
        if (Settings.micNoise) schedule()
    }
    // control values the plugin gets: { "control name": number }
    function controls(id) {
        const e = engineInfo(id), c = {}
        for (const p of e.params) {
            if (!p.ctl) continue
            const v = Number(param(id, p.key))
            c[p.ctl] = p.type === "toggle" ? (v ? 1 : 0) : v * (p.scale || 1)
        }
        return c
    }
    function restartParams(id) {
        const e = engineInfo(id)
        return e.params.filter(p => p.restart).map(p => p.key + "=" + param(id, p.key)).join(",")
    }

    function gains() {
        const g = Settings.micEqGains
        return bands.map((b, i) => g && g[i] !== undefined ? Number(g[i]) : 0)
    }
    function setGain(i, v) { const g = gains(); g[i] = v; Settings.micEqGains = g; schedule() }
    function setGains(g) { Settings.micEqGains = g.slice(); schedule() }
    function setPreset(id) { if (presets[id]) { console.log("[micfx] preset", id); Settings.micEqGains = presets[id].slice(); schedule() } }
    function presetOf() {
        const g = gains()
        for (const k in presets) if (presets[k].every((v, i) => v === g[i])) return k
        return "custom"
    }
    // the physical mic to filter: picking another input while the chain runs changes it
    function setTarget(name) {
        if (!name || name === nodeName) return
        console.log("[micfx] source ->", name)
        Settings.micFxSource = name
        if (wanted) schedule()
    }
    function physicalSource() {
        const cur = Audio.source && Audio.source.name !== nodeName ? Audio.source.name : ""
        if (cur !== "") return cur
        if (Settings.micFxSource !== "") return Settings.micFxSource
        const other = Audio.sources[0]
        return other ? other.name : ""
    }

    function num(v) { return Number(v).toFixed(Math.abs(v) < 1 && v !== 0 ? 4 : 1) }
    function ctlText(c) { return Object.keys(c).map(k => JSON.stringify(k) + " = " + num(c[k])).join(" ") }
    // the noise suppressor inside the filter graph (null: none, or WebRTC, which runs before the graph)
    function noiseNode() {
        if (!noise || current.type === "webrtc") return null
        const e = current, f = found[engine]
        const body = e.type === "lv2" ? 'type = lv2 name = ns plugin = "' + e.uri + '"'
                                      : 'type = ladspa name = ns plugin = "' + f.path + '" label = ' + e.label
        return { text: "{ " + body + " control = { " + ctlText(controls(engine)) + " } }", inp: e.inp, out: e.out }
    }
    function graph() {
        const nodes = [], links = []
        const ns = noiseNode()
        if (ns) nodes.push(ns)
        if (Settings.micEq) {
            nodes.push({ text: '{ type = builtin name = hp label = bq_highpass control = { "Freq" = 80.0 "Q" = 0.707 } }', inp: "In", out: "Out" })
            const g = gains()
            bands.forEach((b, i) => nodes.push({ text: '{ type = builtin name = eq' + i + ' label = ' + b.label + ' control = { "Freq" = '
                + b.freq.toFixed(1) + ' "Q" = ' + b.q + ' "Gain" = ' + g[i].toFixed(1) + ' } }', inp: "In", out: "Out" }))
        }
        if (nodes.length === 0) nodes.push({ text: "{ type = builtin name = pass label = copy }", inp: "In", out: "Out" })
        const name = t => t.match(/name = (\w+)/)[1]
        for (let i = 1; i < nodes.length; i++)
            links.push('{ output = "' + name(nodes[i - 1].text) + ':' + nodes[i - 1].out + '" input = "' + name(nodes[i].text) + ':' + nodes[i].inp + '" }')
        const first = nodes[0], last = nodes[nodes.length - 1]
        return "nodes = [\n" + nodes.map(n => "          " + n.text).join("\n") + "\n        ]\n        links = [ " + links.join(" ") + " ]\n"
            + '        inputs = [ "' + name(first.text) + ":" + first.inp + '" ]\n        outputs = [ "' + name(last.text) + ":" + last.out + '" ]'
    }
    // the filter-chain: the noise engine and / or the equalizer. With WebRTC it captures the echo-cancel source.
    function args(src) {
        console.log("[micfx] noise=" + noise + " engine=" + engine + " params=" + JSON.stringify(noise ? controls(engine) : {})
            + " eq=" + Settings.micEq + " gains=" + JSON.stringify(gains()))
        const from = webrtcOn ? nodeName + "_ns" : src
        return "      node.description = \"Monolith Mic\"\n      media.name = \"Monolith Mic\"\n"
            + "      filter.graph = {\n        " + graph() + "\n      }\n"
            + "      audio.rate = 48000\n      audio.channels = 1\n      audio.position = [ MONO ]\n"
            + "      capture.props = { node.name = \"" + (webrtcOn ? nodeName + "_fc" : nodeName + "_capture") + "\" node.passive = true stream.dont-remix = true"
            + (from !== "" ? " target.object = " + JSON.stringify(from) : "") + " }\n"
            + "      playback.props = { node.name = \"" + nodeName + "\" media.class = Audio/Source }\n"
    }
    // WebRTC: PipeWire's echo-cancel with the webrtc library, the default output's monitor as the echo reference.
    // (webrtc.transient_suppression is left out: no measurable effect on typing with webrtc-audio-processing 1.3)
    // Without the equalizer its source is Monolith Mic itself; with it, a hidden stage the filter-chain captures.
    function webrtcModule(src) {
        const on = k => param("webrtc", k) ? "true" : "false"
        const stage = Settings.micEq
        return "  { name = libpipewire-module-echo-cancel\n    args = {\n"
            + "      library.name = aec/libspa-aec-webrtc\n      monitor.mode = true\n"
            + "      audio.rate = 48000\n      audio.channels = 1\n      audio.position = [ MONO ]\n"
            + "      aec.args = { webrtc.noise_suppression = true webrtc.high_pass_filter = " + on("hpf")
            + " webrtc.gain_control = " + on("agc") + " webrtc.voice_detection = false }\n"
            + "      capture.props = { node.name = \"" + nodeName + "_capture\" node.passive = true"
            + (src !== "" ? " target.object = " + JSON.stringify(src) : "") + " }\n"
            + "      source.props = { node.name = \"" + (stage ? nodeName + "_ns" : nodeName) + "\" node.description = \""
            + (stage ? "Monolith Mic (WebRTC)" : "Monolith Mic") + "\" media.name = \"Monolith Mic\"" + (stage ? " node.virtual = true" : "") + " }\n"
            + "      playback.props = { node.name = \"" + nodeName + "_aec_play\" }\n"
            + "      sink.props = { node.name = \"" + nodeName + "_aec_sink\" }\n"
            + "    }\n  }\n"
    }
    function modules(src) {
        let m = ""
        if (webrtcOn) {
            console.log("[micfx] webrtc " + restartParams("webrtc") + " eq=" + Settings.micEq)
            m += webrtcModule(src)
            if (!Settings.micEq) return m
        }
        return m + "  { name = libpipewire-module-filter-chain\n    args = {\n" + args(src) + "    }\n  }\n"
    }
    function env() {
        if (!noise) return []
        const f = found[engine]
        if (engine === "dpdfnet") {
            const x = String(f.extra || "").split(";"), models = x[0] || "", ort = x[1] || "", have = (x[2] || "").split(",")
            let m = String(param("dpdfnet", "model"))
            if (have.indexOf(m) < 0 && have[0]) m = have[0]
            const e = models !== "" ? ["HUSHMIC_MODEL_PATH=" + models + "/" + m + "_48khz_hr.onnx"] : []
            return ort !== "" ? e.concat(["ORT_DYLIB_PATH=" + ort]) : e
        }
        // lilv finds the bundle through LV2_PATH (the folder it was found in, then the usual ones)
        if (current.type === "lv2") return ["LV2_PATH=" + [f.path, home + "/.lv2", "/usr/lib/lv2", "/usr/local/lib/lv2"].join(":")]
        return []
    }
    function structure() {
        return "noise=" + noise + (noise ? " engine=" + engine + " at=" + (found[engine] || {}).path + " " + restartParams(engine) : "") + " eq=" + Settings.micEq
    }

    // [["node:Control", value], ...] sent live while the chain keeps its layout
    function liveParams() {
        const p = []
        if (noise && current.type !== "webrtc") {
            const c = controls(engine)
            for (const k in c) p.push(["ns:" + k, c[k]])
        }
        if (Settings.micEq) gains().forEach((g, i) => p.push(["eq" + i + ":Gain", g]))
        return p
    }
    function config(src) { return chain.config(src) }   // the whole pipewire -c file (tests/bench-micnoise.sh)
    function schedule() { chain.schedule() }
    function check() { if (!checkProc.running) checkProc.running = true }
    property bool booting: false
    // the plugin check comes first: `wanted` depends on it
    function init() {
        booting = true
        if (Settings.loaded) check(); else Settings.loadedOnce.connect(check)
    }

    // ── install / remove (in a terminal: sudo and the AUR helper ask there), then look again ──
    property string pending: ""       // engine being installed / removed
    function install(id) { runInTerminal("install", id) }
    function remove(id) { runInTerminal("remove", id) }
    function runInTerminal(what, id) {
        if (!engineInfo(id)) return
        console.log("[micfx] " + what + " " + id)
        pending = id
        Quickshell.execDetached([Config.terminal, "-e", "sh", "-c", 'sh "$0" ' + what + ' "$1"; echo; printf "Enter... "; read x', script, id])
        poll.left = 100
        poll.restart()
    }
    // the terminal may return at once (single-instance terminals): look again every 3 s for 5 min, until it changes
    Timer {
        id: poll
        property int left: 0
        property string before: ""
        interval: 3000; repeat: true
        onRunningChanged: if (running) before = JSON.stringify(root.found)
        onTriggered: {
            if (--left <= 0 || JSON.stringify(root.found) !== before) { stop(); root.pending = ""; return }
            root.check()
        }
    }

    FxChain {
        id: chain
        tag: root.tag
        unit: "monolith-micfx"
        nodeName: root.nodeName
        kind: "source"
        description: "Monolith microphone effects"
        conf: Settings.dir + "/micfx.conf"
        wanted: root.wanted
        makeTarget: () => { const s = root.wanted ? root.physicalSource() : Settings.micFxSource; if (root.wanted && s !== "") Settings.micFxSource = s; return s }
        makeArgs: src => root.args(src)
        makeModules: src => root.modules(src)
        makeEnv: () => root.env()
        // the filter-chain's capture side holds the live controls; with WebRTC it captures the echo-cancel stage
        paramNode: root.webrtcOn ? root.nodeName + "_fc" : root.nodeName + "_capture"
        streamNode: "monolith_mic_capture"
        makeStructure: () => root.structure()
        makeParams: () => root.liveParams()
    }
    Process {
        id: checkProc
        command: ["bash", root.script, "detect"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = {}, busy = []
                let pm = "", aur = "", cc = false
                for (const line of text.split("\n")) {
                    const c = line.split("\t")
                    if (c.length < 2) continue
                    if (c[0] === "pm") pm = c[1]
                    else if (c[0] === "aur") aur = c[1]
                    else if (c[0] === "cc") cc = c[1] === "1"
                    else if (c[0] === "busy") busy.push(c[1])
                    else if (root.engineInfo(c[0])) f[c[0]] = { path: c[1], extra: c[2] || "", broken: c[3] || "" }
                }
                const changed = JSON.stringify(f) !== JSON.stringify(root.found)
                root.found = f; root.pm = pm; root.aurHelper = aur; root.canBuild = cc; root.busy = busy
                console.log("[micfx] engines: " + (Object.keys(f).map(k => k + (f[k].broken ? "(broken: " + f[k].broken + ")" : "")).join(" ") || "none")
                    + " (pm " + pm + (aur ? ", aur " + aur : "") + ")"
                    + (busy.length ? "; also running: " + busy.join(" ") : ""))
                // a plugin installed or removed changes the chain (a missing one is left out of it)
                if (root.booting) { root.booting = false; chain.apply() }   // no-op when the unit already runs this config
                else if (changed) root.schedule()
                root.checked = true
            }
        }
        onExited: code => { if (code !== 0) console.warn("[micfx] micnoise.sh detect exited with", code) }
    }
}
