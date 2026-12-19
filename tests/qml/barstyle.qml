import QtQuick
import Quickshell
import "core"
import "components"

// Harness for tests/test-shell.sh: the bar modules' look per theme. The default theme has its own refinement
// (capsule plate with room around the content, icons a step above the text, SemiBold values with a dimmer unit,
// a larger clock); the Nothing theme must keep the values it always had. Run once per theme (nothing.json in
// HOME or not) and once more per theme with the bar on the left (pad / icon of a vertical bar).
ShellRoot {
    id: root
    FloatingWindow {
        visible: true
        implicitWidth: 400; implicitHeight: 80
        color: "black"
        Row {
            BarItem { id: item; BarTxt { id: txt; text: "Conectado" } }
            BarValue { id: val; value: "42"; unit: "%" }
            BarValue { id: bare; value: "7" }
        }
    }
    Timer {
        interval: 600; running: true
        onTriggered: {
            console.log("RESULT theme=" + (Theme.nothing ? "nothing" : "default"))
            console.log("RESULT plate=" + [Theme.barPad, item.pad, item.plate.radius, item.plate.height].join("/"))
            console.log("RESULT icon=" + Theme.barIcon + "/" + Theme.barIconGap)
            console.log("RESULT weight=" + txt.font.weight)
            console.log("RESULT clock=" + Theme.barClockSize)
            console.log("RESULT value=" + val.children.filter(c => c.visible).map(c => c.text).join("|"))
            console.log("RESULT bare=" + bare.children.filter(c => c.visible).map(c => c.text).join("|"))
            console.log("RESULT pad=" + (Settings.barVertical ? "vertical" : "horizontal") + "/" + Theme.barPad)
            Qt.quit()
        }
    }
}
