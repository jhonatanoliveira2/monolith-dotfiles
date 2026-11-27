import QtQuick
import "../core"
import "../services"
import "../components"

// Noise suppression centre (Settings > Microphone, under the "Noise suppression" switch): the engines of
// services/MicFx.qml grouped as AI and classic DSP. A row shows the name, its state, CPU and latency; clicking an
// installed engine makes it the one in use (live, no restart of the session) and opens its details: what it is,
// its own settings, install / remove. Only one engine runs at a time.
Rectangle {
    id: root
    property string open: MicFx.engine          // the engine whose details are shown
    readonly property real maxCpu: Math.max.apply(null, MicFx.engines.map(e => e.cpu || 0))
    readonly property real maxLatency: Math.max.apply(null, MicFx.engines.map(e => e.latency || 0))
    function tr(pair) { return Labels.pick(pair) }
    function n(v) { return Settings.language === "en" ? String(v) : String(v).replace(".", ",") }

    height: col.implicitHeight + 24
    radius: Theme.radius
    color: Theme.tint(0.03)
    border.width: 1; border.color: Theme.line

    Column {
        id: col
        x: 12; y: 12; width: parent.width - 24
        spacing: 6

        // ── state ──
        Txt {
            width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false
            color: MicFx.noise ? Theme.accent : Theme.grayMid
            text: !MicFx.checked ? root.tr(["Procurando plugins…", "Looking for plugins…"])
                : !Settings.micNoise ? root.tr(["Desligada. Escolha um motor e ligue a supressão acima.", "Off. Pick an engine and turn suppression on above."])
                : MicFx.noise ? root.tr(["Em uso: ", "In use: "]) + MicFx.current.name
                : root.tr(["O motor escolhido (" + MicFx.current.name + ") não está instalado: o microfone segue sem supressão.",
                          "The chosen engine (" + MicFx.current.name + ") is not installed: the microphone runs without suppression."])
        }
        Txt {
            visible: MicFx.busy.length > 0
            width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false; color: Theme.foreground
            text: root.tr(["Também aberto: ", "Also running: "]) + MicFx.busy.join(", ")
                + root.tr([". Use um só supressor: dois em série deixam a voz robótica.", ". Use one suppressor only: two in a row make the voice robotic."])
        }

        // ── engines ──
        Repeater {
            model: [["ai", ["Com IA", "AI"]], ["dsp", ["Clássicos (DSP)", "Classic (DSP)"]]]
            delegate: Column {
                id: group
                required property var modelData
                width: col.width
                spacing: 4
                Section { width: parent.width; text: root.tr(group.modelData[1]) }
                Repeater {
                    model: MicFx.engines.filter(e => e.kind === group.modelData[0])
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        readonly property var e: modelData
                        readonly property bool inst: MicFx.installed(e.id)
                        readonly property bool present: MicFx.present(e.id)
                        readonly property string broken: MicFx.brokenWhy(e.id)
                        readonly property bool using: MicFx.engine === e.id
                        readonly property bool expanded: root.open === e.id
                        readonly property string from: MicFx.source(e.id)
                        width: group.width
                        height: body.implicitHeight + 16
                        radius: Theme.radius
                        color: head.pressed ? Theme.pressed : head.containsMouse && !expanded ? Theme.hover : using ? Theme.selected : "transparent"
                        border.width: 1
                        border.color: using ? Theme.accent : expanded ? Theme.selectedBorder : Theme.line
                        Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                        clip: true

                        MouseArea {
                            id: head
                            width: parent.width; height: top.height + 16
                            hoverEnabled: true
                            onClicked: {
                                root.open = row.e.id
                                if (row.inst) MicFx.setEngine(row.e.id)
                            }
                        }
                        Column {
                            id: body
                            x: 10; y: 8; width: parent.width - 20
                            spacing: 8

                            // name, state, cost
                            Item {
                                id: top
                                width: parent.width; height: 34
                                Rectangle {
                                    id: dot
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 10; height: 10; radius: 5
                                    color: row.using && MicFx.noise ? Theme.accent : "transparent"
                                    border.width: 1; border.color: row.using ? Theme.accent : Theme.grayMid
                                }
                                Column {
                                    anchors { left: dot.right; leftMargin: 10; right: cost.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    Txt { width: parent.width; elide: Text.ElideRight; text: row.e.name; color: row.inst ? Theme.white : Theme.grayLight }
                                    Txt {
                                        width: parent.width; elide: Text.ElideRight; font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid
                                        text: (row.using && row.inst ? root.tr(["em uso", "in use"]) : row.inst ? root.tr(["instalado", "installed"])
                                              : row.present ? root.tr(["instalado, mas não carrega", "installed, but does not load"])
                                              : row.from !== "" ? root.tr(["disponível", "available"]) : root.tr(["indisponível aqui", "not available here"]))
                                              + " · " + row.e.format
                                    }
                                }
                                // CPU and latency, as short bars against the heaviest engine
                                Column {
                                    id: cost
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    spacing: 3
                                    Repeater {
                                        // null: not measured (the plugin could not be run here)
                                        model: [["CPU", (row.e.cpu || 0) / root.maxCpu, row.e.cpu === null ? "—" : root.n(row.e.cpu) + " %"],
                                                [root.tr(["Lat.", "Lat."]), (row.e.latency || 0) / root.maxLatency, row.e.latency === null ? "—" : row.e.latency + " ms"]]
                                        delegate: Row {
                                            required property var modelData
                                            spacing: 6
                                            Txt { width: 28; text: modelData[0]; font.pixelSize: 9; color: Theme.grayMid; font.bold: false; anchors.verticalCenter: parent.verticalCenter }
                                            Rectangle {
                                                width: 44; height: 4; radius: 2; color: Theme.grayDark; anchors.verticalCenter: parent.verticalCenter
                                                Rectangle { visible: modelData[1] > 0; width: Math.max(3, parent.width * modelData[1]); height: parent.height; radius: 2; color: row.using ? Theme.accent : Theme.grayLight }
                                            }
                                            Txt { width: 46; text: modelData[2]; font.pixelSize: 9; color: Theme.grayLight; font.bold: false; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter }
                                        }
                                    }
                                }
                            }

                            // details
                            Column {
                                visible: row.expanded
                                width: parent.width
                                spacing: 6
                                Txt { width: parent.width; wrapMode: Text.Wrap; font.bold: false; text: root.tr(row.e.desc) }
                                Txt {
                                    width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid
                                    text: root.tr(["Tecnologia: ", "Technology: "]) + root.tr(row.e.tech) + "\n" + root.tr(["Licença: ", "License: "]) + row.e.license
                                        + (row.inst && MicFx.found[row.e.id] ? "\n" + MicFx.found[row.e.id].path : "")
                                }

                                // the engine's own settings (saved even while another engine is in use)
                                Repeater {
                                    model: row.inst ? row.e.params.filter(p => !p.when || MicFx.param(row.e.id, p.when)) : []
                                    delegate: Item {
                                        id: prm
                                        required property var modelData
                                        readonly property var p: modelData
                                        readonly property var value: MicFx.param(row.e.id, p.key)
                                        width: body.width; height: 28
                                        SettingSlider {
                                            visible: !prm.p.type || prm.p.type === "slider"
                                            anchors.fill: parent; anchors.leftMargin: -10; anchors.rightMargin: -10
                                            label: root.tr(prm.p.label)
                                            from: prm.p.min || 0; to: prm.p.max || 1; suffix: prm.p.suffix || ""; valueWidth: 64
                                            value: Number(prm.value)
                                            onCommit: v => MicFx.setParam(row.e.id, prm.p.key, Math.round(v / prm.p.step) * prm.p.step)
                                        }
                                        Txt {
                                            visible: prm.p.type === "toggle" || prm.p.type === "choice"
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.tr(prm.p.label); font.bold: false
                                        }
                                        Toggle {
                                            visible: prm.p.type === "toggle"
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            checked: !!Number(prm.value)
                                            onToggled: c => MicFx.setParam(row.e.id, prm.p.key, c ? 1 : 0)
                                        }
                                        Row {
                                            visible: prm.p.type === "choice"
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: 4
                                            Repeater {
                                                model: prm.p.type === "choice" ? prm.p.options : []
                                                delegate: Btn {
                                                    required property var modelData
                                                    compact: true
                                                    text: root.tr(modelData.l)
                                                    active: String(prm.value) === String(modelData.v)
                                                    onActivated: MicFx.setParam(row.e.id, prm.p.key, modelData.v)
                                                }
                                            }
                                        }
                                    }
                                }
                                Txt {
                                    visible: row.inst && row.e.params.length === 0
                                    width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid
                                    text: root.tr(["Sem ajustes: o PipeWire não alcança os parâmetros deste plugin.", "No settings: PipeWire cannot reach this plugin's parameters."])
                                }
                                Txt {
                                    visible: row.broken !== ""
                                    width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false; color: Theme.foreground
                                    text: root.tr(["Não carrega (" + row.broken + "); fica fora da cadeia para o microfone não ficar mudo.",
                                                   "Does not load (" + row.broken + "); kept out of the chain so the microphone is not silenced."])
                                }
                                Txt {
                                    visible: MicFx.pending === row.e.id
                                    width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false; color: Theme.accent
                                    text: root.tr(["Continue no terminal; esta lista se atualiza sozinha.", "Go on in the terminal; this list updates by itself."])
                                }
                                Txt {
                                    visible: !row.present && row.from === ""
                                    width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid
                                    text: row.e.pkg.aur && MicFx.pm === "pacman" ? root.tr(["Vem do AUR: instale yay ou paru primeiro.", "Comes from the AUR: install yay or paru first."])
                                        : root.tr(["Não há pacote dele para este sistema.", "There is no package of it for this system."])
                                }
                                Flow {
                                    width: parent.width; spacing: 4
                                    Btn {
                                        visible: row.inst && !row.using
                                        compact: true; icon: Theme.g(0xf00c); text: root.tr(["Usar", "Use"])
                                        onActivated: MicFx.setEngine(row.e.id)
                                    }
                                    Btn {
                                        visible: !row.present && row.from !== ""
                                        compact: true; icon: Theme.g(0xf019)
                                        text: row.from === "build" ? root.tr(["Compilar", "Build"]) : row.from === "download" ? root.tr(["Baixar", "Download"])
                                            : row.from === "nix" ? root.tr(["Como instalar (NixOS)", "How to install (NixOS)"])
                                            : root.tr(["Instalar", "Install"]) + (row.from === "aur" ? " (AUR, " + MicFx.aurHelper + ")" : "")
                                        onActivated: MicFx.install(row.e.id)
                                    }
                                    Btn {
                                        visible: row.present && row.e.type !== "webrtc"
                                        compact: true; confirm: true; icon: Theme.g(0xf1f8); text: root.tr(["Remover", "Remove"])
                                        onActivated: MicFx.remove(row.e.id)
                                    }
                                    Btn {
                                        visible: row.inst && row.e.params.length > 0
                                        compact: true; icon: Theme.g(0xf0e2); text: root.tr(["Padrões", "Defaults"])
                                        onActivated: MicFx.resetParams(row.e.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── evaluated, not run ──
        Drawer {
            width: parent.width
            title: root.tr(["Avaliados e não integrados", "Evaluated, not integrated"])
            summary: String(MicFx.unsupported.length)
            Column {
                width: parent.width; spacing: 6
                Repeater {
                    model: MicFx.unsupported
                    delegate: Txt {
                        required property var modelData
                        x: 10; width: parent.width - 20; wrapMode: Text.Wrap; font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid
                        text: "<b>" + modelData.name + "</b>: " + root.tr(modelData.why)
                        textFormat: Text.StyledText
                    }
                }
            }
        }
    }
}
