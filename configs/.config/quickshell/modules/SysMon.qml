import QtQuick
import "../core"
import "../services"
import "../components"

// CPU / GPU temperature (hottest sensor) and RAM, like the old custom/sysmon module.
// On a side bar only the glyphs show (larger); the colour and the alert background still flag heat.
MenuButton {
    id: root
    menu: "stats"
    spacing: Theme.nothing ? 10 : 9          // default theme: the readings closer together than the modules around
    alert: Stats.level === "critical"
    readonly property color tone: Stats.level === "normal" ? BarTheme.grayLight : BarTheme.foreground

    component Stat: Grid {
        property string glyph: ""
        property string value: ""
        property string unit: ""
        property color tone: BarTheme.grayLight     // passed in: inline components do not see this file's ids
        columns: Settings.barVertical ? 1 : 2
        columnSpacing: Theme.barIconGap
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Theme.nothing ? Grid.AlignTop : Grid.AlignVCenter   // default: the 15 px icon on the text's centre
        BarTxt { text: parent.glyph; color: parent.tone; font.pixelSize: Theme.barIcon }
        BarValue { visible: !Settings.barVertical; value: parent.value; unit: parent.unit; color: parent.tone }
    }
    Stat { visible: Stats.cpuTemp >= 0; glyph: Theme.glyph.cpu; value: Stats.cpuTemp; unit: "°"; tone: root.tone }
    Stat { visible: Stats.gpuTemp >= 0; glyph: Theme.glyph.gpu; value: Stats.gpuTemp; unit: "°"; tone: root.tone }
    Stat { glyph: Theme.glyph.ram; value: Stats.ramPct; unit: "%"; tone: root.tone }
}
