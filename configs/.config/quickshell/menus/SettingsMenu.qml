import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"
import "../components"
import "../settings"

// Quick menu (Arch button): profile, switches, sliders, Hyprland options, shortcuts and session actions.
// Which sections show, their order and the buttons inside are chosen in Settings > Appearance.
MenuWindow {
    id: win
    menu: "settings"
    panelWidth: 360
    maxHeight: 760

    Item {
        id: ui
        width: parent ? parent.width : 0
        implicitHeight: col.implicitHeight

        readonly property var switches: QuickMenu.toggles.filter(t => !t.when || t.when())
        // Settings is the header's gear when both are on, a button of its own otherwise
        readonly property bool gear: QuickMenu.sections.some(s => s.id === "header" && s.on) && QuickMenu.sections.some(s => s.id === "settings" && s.on)
        // sections with something to show, in the saved order; a string, so the menu is rebuilt only when it changes
        readonly property string order: QuickMenu.sections.filter(s => s.on && !(s.id === "settings" && gear)
            && !(s.id === "toggles" && !switches.length) && !(s.id === "shortcuts" && !QuickMenu.shortcuts.length)
            && !(s.id === "session" && !QuickMenu.session.length)).map(s => s.id).join(",")

        // the button waiting for its second click: one at a time, none once the menu closes
        property string armed: ""
        readonly property string sure: Config.language === "en" ? "Confirm?" : "Certeza?"
        function press(id, confirm, run) {
            if (confirm && armed !== id) { armed = id; disarm.restart(); return }
            armed = ""
            run()
        }
        Timer { id: disarm; interval: 2500; onTriggered: ui.armed = "" }
        Connections { target: win; function onShownChanged() { ui.armed = "" } }
        Component.onCompleted: Sys.refresh()

        // one row of `n` names: the same size for all, smaller only when the longest word does not fit in `w`
        FontMetrics { id: fm; font.family: Theme.font; font.pixelSize: Theme.small; font.bold: true }
        function fit(names, w) {
            const longest = Math.max.apply(null, names.join(" ").split(/\s+/).map(s => fm.advanceWidth(s)))
            return longest <= w ? Theme.small : Math.max(9, Math.floor(Theme.small * w / longest))
        }

        Column {
            id: col
            x: 4; width: parent.width - 8          // 12 px from the panel's edge, with MenuWindow's 8
            topPadding: 4; bottomPadding: 4

            Repeater {
                model: ui.order ? ui.order.split(",") : []
                delegate: Column {
                    id: block
                    required property string modelData
                    required property int index
                    // switches and sliders next to each other are one group
                    readonly property bool joined: index > 0 && /^(toggles,sliders|sliders,toggles)$/.test(ui.order.split(",").slice(index - 1, index + 1).join(","))
                    width: col.width
                    Item {
                        visible: block.index > 0
                        width: parent.width; height: block.joined ? 4 : 17
                        Rectangle { visible: !block.joined; y: 8; width: parent.width; height: 1; color: Theme.line }
                    }
                    Loader {
                        width: parent.width
                        sourceComponent: ({ header: header, settings: settingsBtn, toggles: toggles, sliders: sliders,
                                            hyprland: hyprland, shortcuts: shortcuts, session: session })[block.modelData]
                    }
                }
            }
        }

        Component {
            id: header
            Item {
                height: 44
                Row {
                    visible: Settings.profileInMenu
                    anchors { left: parent.left; right: cog.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    Avatar { id: face; width: 40; height: 40; source: Profile.avatar; initial: Profile.initial }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter; spacing: 2
                        width: parent.width - face.width - parent.spacing
                        Txt { width: parent.width; text: Profile.name; textFormat: Text.PlainText; color: Theme.white; font.pixelSize: 15 }
                        Txt { width: parent.width; text: Profile.subtitle; textFormat: Text.PlainText; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
                    }
                }
                Row {
                    visible: !Settings.profileInMenu
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    Avatar { visible: Settings.profileAsLogo; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter; source: Profile.avatar; initial: Profile.initial }
                    Txt { text: (Settings.profileAsLogo ? "" : Theme.glyph.distro + "   ") + "MONOLITH"; color: Theme.white; font.pixelSize: 15 }
                }
                Rectangle {
                    id: cog
                    visible: ui.gear
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: visible ? 32 : 0; height: 32; radius: 16
                    color: cm.pressed ? Theme.pressed : cm.containsMouse ? Theme.hover : "transparent"
                    border.width: Theme.nothing ? 1 : 0; border.color: Nothing.line
                    Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                    Txt { anchors.centerIn: parent; text: Theme.glyph.cog; font.pixelSize: 15; color: cm.containsMouse ? Theme.white : Theme.grayLight }
                    MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: Popups.openApp("system") }
                }
            }
        }
        Component {
            id: settingsBtn
            Btn { icon: Theme.glyph.cog; text: Labels.t("settingsTitle"); onActivated: Popups.openApp("system") }
        }
        Component {
            id: toggles
            Flow {
                spacing: 8
                Repeater {
                    model: ui.switches
                    delegate: Rectangle {
                        id: sw
                        required property var modelData
                        required property int index
                        readonly property bool on: !!modelData.get()
                        readonly property bool alone: index === ui.switches.length - 1 && index % 2 === 0
                        width: alone ? col.width : (col.width - 8) / 2; height: 44; radius: 12
                        color: on ? (sm.pressed ? Theme.grayLight : sm.containsMouse ? Theme.foreground : Theme.white)
                             : sm.pressed ? Theme.pressed : Theme.tint(sm.containsMouse ? 0.12 : 0.07)
                        border.width: Theme.nothing && !on ? 1 : 0; border.color: Nothing.line
                        Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                        Txt {
                            id: si
                            x: 12; width: 20; anchors.verticalCenter: parent.verticalCenter
                            text: sw.modelData.icon; font.pixelSize: 15; color: sw.on ? Theme.onAccent : Theme.grayMid
                            Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                        }
                        Txt {
                            anchors { left: si.right; leftMargin: 6; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            text: sw.modelData.label(); color: sw.on ? Theme.onAccent : Theme.grayLight
                            wrapMode: Text.WordWrap; maximumLineCount: 2; lineHeight: 0.95
                            Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                        }
                        MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: sw.modelData.set(!sw.on) }
                    }
                }
            }
        }
        Component {
            id: sliders
            Column {
                Repeater {
                    model: [{ icon: () => Audio.glyph(), get: () => Audio.volume, set: v => Audio.setVolume(v) }]
                        .concat(Brightness.available ? [{ icon: () => Theme.glyph.backlight, get: () => Brightness.fraction, set: v => Brightness.set(v) }] : [])
                    delegate: Item {
                        id: line
                        required property var modelData
                        width: col.width; height: 40
                        Txt { id: li; x: 12; width: 20; anchors.verticalCenter: parent.verticalCenter; text: line.modelData.icon(); font.pixelSize: 15; color: Theme.grayMid }
                        ThinSlider { anchors { left: li.right; leftMargin: 6; right: lp.left; rightMargin: 8; verticalCenter: parent.verticalCenter } value: line.modelData.get(); onMoved: v => line.modelData.set(v) }
                        Txt { id: lp; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 40; horizontalAlignment: Text.AlignRight; text: Math.round(line.modelData.get() * 100) + "%" }
                    }
                }
            }
        }
        Component {
            id: hyprland
            Column {
                spacing: 2
                Txt { x: 10; height: 22; text: "HYPRLAND"; color: Theme.grayMid; font.pixelSize: Theme.small; font.letterSpacing: 1 }
                ToggleRow { width: parent.width; icon: Theme.glyph.animations; label: Strings.t("animations"); checked: !!Sys.values.animations; onToggled: c => Sys.setValue("animations", c ? 1 : 0) }
                ToggleRow { width: parent.width; icon: Theme.glyph.config; label: Strings.t("blur"); checked: !!Sys.values.blur; onToggled: c => Sys.setValue("blur", c ? 1 : 0) }
                ToggleRow { width: parent.width; icon: Theme.glyph.config; label: Strings.t("shadows"); checked: !!Sys.values.shadow; onToggled: c => Sys.setValue("shadow", c ? 1 : 0) }
                SettingSlider { width: parent.width; label: Strings.t("gapsIn"); from: 0; to: 30; value: Sys.values.gapsIn || 0; onCommit: v => Sys.setValue("gapsIn", v) }
                SettingSlider { width: parent.width; label: Strings.t("gapsOut"); from: 0; to: 60; value: Sys.values.gapsOut || 0; onCommit: v => Sys.setValue("gapsOut", v) }
                SettingSlider { width: parent.width; label: Strings.t("border"); from: 0; to: 8; value: Sys.values.borderSize || 0; suffix: "px"; onCommit: v => Sys.setValue("borderSize", v) }
                SettingSlider { width: parent.width; label: Strings.t("rounding"); from: 0; to: 20; value: Sys.values.rounding || 0; suffix: "px"; onCommit: v => Sys.setValue("rounding", v) }
            }
        }
        Component {
            id: shortcuts
            GridLayout {
                columns: 3; columnSpacing: 4; rowSpacing: 4
                Repeater {
                    model: QuickMenu.shortcuts.map((s, i) => ({ id: "shortcut" + i, icon: QuickMenu.icon(s), name: QuickMenu.label(s), confirm: !!s.confirm,
                                                                width: (col.width - 8) / 3, size: Theme.small, run: () => QuickMenu.run(s) }))
                    delegate: tile
                }
            }
        }
        Component {
            id: session
            GridLayout {
                id: row
                readonly property var acts: QuickMenu.session
                readonly property real each: col.width / acts.length
                readonly property int size: ui.fit(acts.map(s => Strings.t(s.id)).concat(ui.sure), Math.min(each, 112) - 2)
                columns: acts.length; columnSpacing: 0
                Repeater {
                    model: row.acts.map(s => ({ id: s.id, icon: s.icon, name: Strings.t(s.id), confirm: !!s.confirm, width: row.each, size: row.size, run: s.run }))
                    delegate: tile
                }
            }
        }

        // icon over its name, shared by the shortcuts and the session. Not a named inline component: a running
        // shell cannot reload a file that gains one.
        Component {
            id: tile
            Rectangle {
                id: t
                required property var modelData
                readonly property bool armed: ui.armed === modelData.id
                Layout.preferredWidth: modelData.width
                Layout.fillHeight: true          // as tall as the tallest of its row
                implicitHeight: 8 + 16 + 6 + name.implicitHeight + 8
                radius: 8
                color: armed ? Theme.white : tm.pressed ? Theme.pressed : tm.containsMouse ? Theme.hover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                Txt {
                    y: 8; height: 16; anchors.horizontalCenter: parent.horizontalCenter
                    text: t.modelData.icon; font.pixelSize: 16
                    color: t.armed ? Theme.onAccent : tm.containsMouse ? Theme.white : Theme.grayLight
                    Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                }
                // keeps its place, so the size does not change when the question replaces it
                Txt {
                    id: name
                    y: 30; width: parent.width
                    visible: !t.armed
                    text: t.modelData.name; textFormat: Text.PlainText; font.pixelSize: t.modelData.size
                    color: tm.containsMouse ? Theme.white : Theme.grayLight
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 2
                }
                Txt {
                    y: 30; width: parent.width
                    visible: t.armed
                    text: ui.sure; font.pixelSize: t.modelData.size; color: Theme.onAccent
                    horizontalAlignment: Text.AlignHCenter
                }
                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: ui.press(t.modelData.id, t.modelData.confirm, t.modelData.run) }
            }
        }
    }
}
