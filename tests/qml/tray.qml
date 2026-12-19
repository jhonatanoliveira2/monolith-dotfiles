import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import "core"
import "menus"
import "modules"
import "menus/tray.js" as TrayJs

// Harness for tests/test-shell.sh: the tray menu. First the pure helpers (menus/tray.js), then the menu itself
// (MenuWindow stubbed) on two fake tray apps (tests/fake-tray.py) living on the test's private bus.
ShellRoot {
    id: root
    readonly property string dir: Quickshell.env("MONOLITH_TEST_TRAY")
    readonly property string early: Theme.nothing + "/" + SystemTray.items.values.length   // both load on first use
    function say(k, v) { console.log("RESULT " + k + "=" + v) }
    function m(t) { const r = TrayJs.meter(t); return r ? r.label + "/" + r.pct + "/" + r.detail : "no" }
    // plain objects stand for QsMenuEntry: "-" a separator, "!x" a disabled item
    function fake(list) { return list.map(t => ({ isSeparator: t === "-", enabled: t !== "-" && t[0] !== "!", text: t === "-" ? "" : t.replace(/^!/, "") })) }
    function names(list, lift) {
        const p = TrayJs.arrange(fake(list), lift)
        return p.rows.map(e => e.isSeparator ? "-" : e.text).join(",") + "|" + (p.note ? p.note.text : "")
    }

    component App: Process {
        property string name: ""
        property string title: ""
        command: ["python3", root.dir + "/fake-tray.py", name, title, root.dir + "/" + name + ".json", root.dir + "/" + name + ".log"]
        stdinEnabled: true
        running: true
        stderr: StdioCollector { onStreamFinished: if (text) console.log("fake-tray:", text) }
    }
    App { id: one; name: "one"; title: "First app" }
    App { id: two; name: "two" }
    function item(id) { return SystemTray.items.values.find(i => i.id === id) || null }

    FloatingWindow {
        visible: true
        implicitWidth: 400; implicitHeight: 600
        color: "black"
        Tray { id: tray; y: 100; window: QtObject { property string screenName: "TEST" } }
        Item { id: iconA; width: 20; height: 20 }
        Item { id: iconB; x: 100; width: 20; height: 20 }
        Loader { id: slot; active: Popups.current === "tray"; sourceComponent: TrayMenu { screenName: "TEST" } }
    }
    readonly property var menu: slot.item
    function shown() { return menu ? menu.page.rows.map(e => e.isSeparator ? "-" : e.text).join(",") : "closed" }
    function sub(text) { menu.activate(menu.page.rows.find(e => e.text === text)) }

    // real clicks on the icons (modules/Tray.qml), when Qt's test module is installed
    property var mouse: null
    Component.onCompleted: { try { mouse = Qt.createQmlObject("import QtTest; TestEvent {}", root) } catch (e) { console.log("no QtTest") } }
    function cell(id) { for (const c of tray.children) if (c.modelData && c.modelData.id === id) return c; return null }
    function press(id, button) { const c = cell(id); mouse.mouseClick(c, c.width / 2, c.height / 2, button, Qt.NoModifier, -1) }
    function state() { return (Popups.trayItem ? Popups.trayItem.id : "-") + (cell("one").open ? "1" : "") + (cell("two").open ? "2" : "") + (cell("two").lit ? "L" : "") }

    property int step: 0
    readonly property var steps: [
        () => {
            say("clean", ["&Quit", "E&xit", "Save && exit", "Salvar & sair", "R&D", "AT&T", "my_file", "_x", "a\nb", "Save &As && go"].map(TrayJs.clean).join("|"))
            say("meter", ["Limite de 5 horas: 0%", "Semanal · todos os modelos: 16% · reinicia em 23 de dez., 9:00", "Plano Pro", "Volume 50%",
                          "X: 100%", "X: 101%", "X: 5.5%", "X:5%", "A: B: 7%", "X: 5% left", ": 5%"].map(m).join("|"))
            say("names", TrayJs.appName ? [["Steam", "3 new", "steam"], ["", "Claude", "Claude_status_icon_1"], ["", "", "Claude_status_icon_1"], [" ", "", "my_app"],
                                           ["", "", "_status_icon_1"]].map(n => TrayJs.appName(n[0], n[1], n[2])).join("|") : "")
            say("lift", names(["Show", "-", "!Pro", "!A: 1%", "!B: 2%", "-", "Quit"], true))
            say("liftTwo", names(["Show", "-", "!Pro", "!x", "!A: 1%", "-", "Quit"], true))
            say("liftFirst", names(["!A: 1%", "-", "Quit"], true))
            say("liftMixed", names(["!A: 1%", "Open", "-", "Quit"], true))
            say("noLift", names(["Show", "-", "!Pro", "!A: 1%"], false))
            say("edges", names(["-", "-", "a", "-", "-", "b", "-"], true))
            say("onlySeps", names(["-", "-"], true))
            say("theme", Theme.nothing ? "nothing" : "default")
        },
        () => {
            if (!mouse) { say("clicks", "skip"); return }
            const out = []
            for (const id of ["one", "two", "two"]) { press(id, Qt.RightButton); out.push(state()) }
            press("two", Qt.RightButton); out.push(state())
            press("two", Qt.LeftButton); press("two", Qt.MiddleButton); out.push(state())
            const c = cell("two"); mouse.mouseWheel(c, 5, 5, Qt.NoButton, Qt.NoModifier, 0, 120, -1)
            Popups.close()
            say("clicks", out.join(","))
        },
        () => {
            say("items", [item("one"), item("two")].map(i => i && i.hasMenu).join("/"))
            Popups.toggleTray(item("one"), "TEST", iconA)
            say("early", menu.ready)                    // the menu has not arrived: no panel yet
        },
        () => {
            say("open", Popups.current + "/" + (Popups.trayItem === item("one")) + "/" + menu.ready)
            say("root", shown() + "|" + menu.page.title + "|" + TrayJs.clean(menu.page.note ? menu.page.note.text : ""))
            say("kinds", menu.page.rows.map(e => TrayJs.kind(e)).join(","))
            say("size", (menu.panelWidth >= 300 && menu.panelWidth <= 380) + "/" + (menu.bodyHeight === menu.content.implicitHeight))
            say("lead", menu.page.lead)
            one.write("label 4 Five hours: 42%\n")
        },
        () => {
            say("live", menu.page.rows[0].text + "/" + menu.page.rows[0].enabled)
            sub("More")
        },
        () => { say("sub", shown() + "|" + menu.page.title + "/" + menu.path.length); sub("Deeper") },
        () => { say("deep", shown() + "/" + menu.path.length); menu.back(); },
        () => {
            say("back", shown() + "/" + menu.path.length)
            const was = menu.bodyHeight
            Popups.toggleTray(item("two"), "TEST", iconB)
            say("held", menu.blank + "/" + (menu.bodyHeight === was))      // the other menu loads: the panel keeps its size
        },
        () => {
            say("switch", Popups.current + "|" + shown() + "|" + menu.page.title + "|" + menu.path.length + "|" + Math.round(Popups.anchorX) + "|" + menu.panelWidth + "|" + menu.page.lead)
            Popups.toggleTray(item("two"), "TEST", iconB)
            say("again", Popups.current + "/" + (Popups.trayItem === null))
            Popups.toggleTray(item("one"), "TEST", iconA)
        },
        () => {
            say("reopen", menu.path.length + "/" + menu.page.title)
            menu.activate(menu.page.rows.find(e => e.text === "Quota"))          // disabled: nothing happens
            say("disabled", Popups.current)
            one.write("menu " + dir + "/one-b.json\n")
        },
        () => {
            say("layout", shown() + "|" + menu.ready)
            sub("Fresh")
            say("click", Popups.current === "" && Popups.trayItem === null)
            Popups.toggleTray(item("two"), "TEST", iconB)
        },
        () => { },
        () => { two.write("menu " + dir + "/empty.json\n") },
        () => { },
        () => {
            say("empty", shown() + "|" + menu.waited + "|" + menu.ready)
            two.write("quit\n")
        },
        () => {
            say("gone", Popups.current + "/" + (item("two") === null))
            Popups.toggleFocused("tray")                // by IPC, with no item: nothing stays open
        },
        () => { say("orphan", Popups.current); Qt.quit() }
    ]
    Timer {
        interval: 450; running: true; repeat: true
        onTriggered: if (root.step < root.steps.length) root.steps[root.step++]()
    }
}
