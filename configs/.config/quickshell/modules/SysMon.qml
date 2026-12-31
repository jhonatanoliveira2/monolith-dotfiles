import QtQuick
import "../core"
import "../services"
import "../components"

// CPU / GPU temperature (hottest sensor) and RAM, like the old custom/sysmon module.
// On a side bar only the glyphs show (larger); the colour and the alert background still flag heat.
// Default theme, horizontal bar: small names instead of glyphs, and only the reading that is hot stands out.
MenuButton {
    id: root
    menu: "stats"
    readonly property bool refined: !Theme.nothing && !root.vertical
    spacing: Theme.nothing ? 10 : 9     // default theme: the readings closer together than the modules around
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
    Stat { visible: !root.refined && Stats.cpuTemp >= 0; glyph: Theme.glyph.cpu; value: Stats.cpuTemp; unit: "°"; tone: root.tone }
    Stat { visible: !root.refined && Stats.gpuTemp >= 0; glyph: Theme.glyph.gpu; value: Stats.gpuTemp; unit: "°"; tone: root.tone }
    Stat { visible: !root.refined; glyph: Theme.glyph.ram; value: Stats.ramPct; unit: "%"; tone: root.tone }
    // name + value on one baseline; the value keeps room for two digits, so the modules around stay still
    Repeater {
        model: root.refined ? ["CPU", "GPU", "RAM"] : []
        delegate: Item {
            id: r
            required property string modelData
            readonly property bool ram: modelData === "RAM"
            readonly property int reading: ram ? Stats.ramPct : modelData === "CPU" ? Stats.cpuTemp : Stats.gpuTemp
            readonly property bool hot: !ram && reading >= 80
            readonly property int weight: !ram && reading >= 90 ? Font.Bold : Theme.barTextWeight
            visible: reading >= 0
            implicitWidth: unit.x + unit.implicitWidth
            implicitHeight: num.implicitHeight
            BarTxt { id: room; visible: false; text: "00"; font.weight: r.weight }
            BarTxt {
                id: label
                anchors.baseline: num.baseline
                text: r.modelData
                font.pixelSize: 10; font.weight: r.weight
                color: r.hot ? BarTheme.white : BarTheme.grayMid
                Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
            }
            BarTxt {
                id: num
                x: label.implicitWidth + Theme.barIconGap
                width: Math.max(room.implicitWidth, implicitWidth)
                horizontalAlignment: Text.AlignRight
                text: r.reading
                font.weight: r.weight
                color: r.hot ? BarTheme.white : BarTheme.grayLight
                Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
            }
            BarTxt {
                id: unit
                x: num.x + num.width + (r.ram ? 0 : -2)      // "°" pulled onto the number, as in BarValue
                text: r.ram ? "%" : "°"
                font.weight: r.weight
                color: r.hot ? BarTheme.white : BarTheme.grayMid
                Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
            }
        }
    }
}
