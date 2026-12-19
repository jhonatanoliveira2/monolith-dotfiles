import QtQuick
import QtQml
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "../core"
import "../components"
import "tray.js" as TrayJs

// Menu of a tray icon (right click, modules/Tray.qml): the app's own D-Bus menu drawn like the shell's menus.
// Top to bottom: the app (or, in a submenu, the way back), its information block, the other groups.
MenuWindow {
    id: win
    menu: "tray"
    panelWidth: 300
    ready: false             // no panel until the app has sent its menu

    readonly property bool mine: Popups.current === menu && Popups.screenName === screenName
    readonly property var target: mine ? Popups.trayItem : null
    property var item: null  // kept while the menu fades out
    onTargetChanged: adopt()
    function adopt() { if (target && target !== item) item = target; if (target) go([]) }

    // the app quit, or took its menu away
    readonly property bool alive: !!item && item.hasMenu && SystemTray.items.values.indexOf(item) >= 0
    onAliveChanged: if (!alive && mine) Popups.close()

    // submenus opened so far, outermost first. Every level keeps its opener: releasing one drops its entries.
    property var path: []
    readonly property var level: path.length ? path[path.length - 1] : null
    function go(entries) { path = entries; waited = false; scrollTop() }
    function back() { go(path.slice(0, -1)) }
    property QsMenuOpener root: QsMenuOpener { menu: win.item ? win.item.menu : null }
    property Variants levels: Variants {
        model: win.path
        QsMenuOpener {
            required property var modelData
            menu: modelData
            onMenuChanged: if (!menu) win.go([])     // the app removed this submenu
        }
    }
    readonly property var opener: level ? levels.instances.find(o => o.modelData === level) || null : root

    // Quickshell 0.3.2 turns a disabled entry into an enabled one when the app updates only its text: whenever an
    // entry becomes enabled, read its real state again
    property Instantiator states: Instantiator {
        model: win.opener ? win.opener.children : null
        Connections {
            required property var modelData
            target: modelData
            function onEnabledChanged() { if (modelData.enabled && modelData.updateLayout) modelData.updateLayout() }
        }
    }

    function activate(entry) {
        if (!mine || !entry || !entry.enabled || entry.isSeparator) return
        if (entry.hasChildren) { go(path.concat([entry])); return }
        entry.triggered()
        Popups.close()
    }

    // everything the panel shows, worked out in one go so its rows and its size never disagree
    readonly property int headHeight: 36
    readonly property var page: {
        const list = opener && opener.children ? opener.children.values : []
        const p = TrayJs.arrange(list, !level)
        const title = level ? TrayJs.clean(level.text) : item ? TrayJs.appName(item.title, item.tooltipTitle, item.id) : ""
        const note = p.note ? TrayJs.clean(p.note.text) : ""
        // icons and check marks get a column only when a clickable entry has one
        const lead = p.rows.reduce((w, e) => e.enabled && !e.isSeparator ? Math.max(w, leadOf(e)) : w, 0)
        let w = 24 + textWidth(title) + (note ? 16 + smallWidth(note) : 0), h = headHeight
        for (const e of p.rows) {
            h += rowHeight(e)
            if (e.isSeparator) continue
            const m = TrayJs.kind(e) === "meter" ? TrayJs.meter(e.text) : null
            w = Math.max(w, m ? Math.max(textWidth(m.label + m.pct + "%") + 16, smallWidth(m.detail))
                              : Math.max(lead, leadOf(e)) + textWidth(TrayJs.clean(e.text)) + (e.hasChildren ? 20 : 0))
        }
        return { rows: p.rows, note: p.note, title: title, lead: lead, height: h,
                 width: Math.max(300, Math.min(380, Math.ceil(w) + 2 * (pad + 10))) }
    }
    function leadOf(e) { return (e.buttonType !== QsMenuButtonType.None ? 24 : 0) + (e.icon ? 24 : 0) }
    function rowHeight(e) {
        const k = TrayJs.kind(e)
        return k === "separator" ? 13 : k === "meter" ? (TrayJs.meter(e.text).detail ? 58 : 40) : 32
    }
    function textWidth(t) { return big.height > 0 ? big.advanceWidth(t) : 0 }
    function smallWidth(t) { return little.height > 0 ? little.advanceWidth(t) : 0 }
    property FontMetrics big: FontMetrics { font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true }
    property FontMetrics little: FontMetrics { font.family: Theme.font; font.pixelSize: Theme.small }

    // A menu arrives a moment after it is asked for. Meanwhile the panel stays closed, or keeps the size of what it
    // showed; if nothing comes, it says the menu is empty.
    readonly property bool blank: page.rows.length === 0
    property bool waited: false
    property Timer patience: Timer { interval: 400; running: win.mine && win.blank && !win.waited; onTriggered: win.waited = true }
    onBlankChanged: waited = false
    property int bodyHeight: headHeight
    readonly property var wanted: page.rows.length || waited ? page : null
    onWantedChanged: settle()
    function settle() {
        if (!wanted) return
        panelWidth = wanted.width
        bodyHeight = wanted.height + (wanted.rows.length ? 0 : 32)
        ready = true
    }
    Component.onCompleted: { adopt(); settle(); if (mine && !alive) Qt.callLater(Popups.close) }

    component Label: Txt { textFormat: Text.PlainText; maximumLineCount: 1 }
    component Small: Label { font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid }
    // hover and press of a clickable row
    component Hit: Rectangle {
        signal clicked
        radius: Theme.radius
        color: area.pressed ? Theme.pressed : area.containsMouse ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
    }
    // check box / radio button, 14 px
    component Mark: Rectangle {
        property int type: QsMenuButtonType.None
        property int check: Qt.Unchecked
        property bool dim: false
        readonly property bool radio: type === QsMenuButtonType.RadioButton
        readonly property bool on: check !== Qt.Unchecked
        readonly property color ink: dim ? Theme.grayMid : Theme.white
        width: 14; height: 14
        radius: radio ? 7 : 4
        color: on && !radio ? ink : "transparent"
        border.width: 1
        border.color: on ? ink : Theme.grayMid
        Rectangle { visible: parent.on && parent.radio; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: parent.ink }
        Rectangle { visible: !parent.radio && parent.check === Qt.PartiallyChecked; anchors.centerIn: parent; width: 6; height: 2; color: Theme.onAccent }
        Label { visible: !parent.radio && parent.check === Qt.Checked; anchors.centerIn: parent; text: Theme.glyph.check; font.pixelSize: 9; color: Theme.onAccent }
    }

    Item {
        width: parent ? parent.width : 0
        implicitHeight: win.bodyHeight

        // the app, with the information block's plain text
        Item {
            visible: !win.level
            width: parent.width; height: 32
            IconImage { id: appIcon; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } implicitSize: 16; source: win.item ? win.item.icon : "" }
            Label { anchors { left: appIcon.right; leftMargin: 8; right: note.left; rightMargin: note.text ? 16 : 0; verticalCenter: parent.verticalCenter } text: win.page.title; color: Theme.white }
            Small {
                id: note
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, (parent.width - 44) / 2)
                text: win.page.note ? TrayJs.clean(win.page.note.text) : ""
            }
        }
        // in a submenu: its name, a click goes back one level
        Hit {
            visible: !!win.level
            width: parent.width; height: 32
            onClicked: win.back()
            Label { id: backArrow; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } width: 16; text: Theme.glyph.left; font.pixelSize: Theme.small; color: Theme.grayMid }
            Label { anchors { left: backArrow.right; leftMargin: 8; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: win.page.title; color: Theme.white }
        }
        Small {
            visible: win.blank && win.waited
            x: 10; y: win.headHeight; width: parent.width - 20; height: 32
            text: Strings.t("trayEmpty")
        }

        Column {
            y: win.headHeight
            width: parent.width
            Repeater {
                // by identity: an entry that changes keeps its row (and its hover)
                model: ScriptModel { values: win.page.rows }
                delegate: Loader {
                    id: row
                    required property var modelData
                    readonly property string kind: TrayJs.kind(modelData)
                    width: parent ? parent.width : 0
                    height: modelData ? win.rowHeight(modelData) : 0
                    sourceComponent: kind === "separator" ? separator : kind === "meter" ? meter : kind === "item" ? entry : null

                    Component {
                        id: separator
                        Item { Rectangle { x: 10; y: 6; width: parent.width - 20; height: 1; color: Theme.line } }
                    }
                    Component {
                        id: meter
                        Item {
                            id: gauge
                            readonly property var info: (row.modelData && TrayJs.meter(row.modelData.text)) || { label: "", pct: 0, detail: "" }
                            Label { anchors { left: parent.left; leftMargin: 10; right: pct.left; rightMargin: 16 } y: 6; height: 18; text: gauge.info.label }
                            Label { id: pct; anchors { right: parent.right; rightMargin: 10 } y: 6; height: 18; text: gauge.info.pct + "%"; color: Theme.white }
                            Rectangle {
                                x: 10; y: 29; width: parent.width - 20; height: 3; radius: 1.5
                                color: Theme.grayDark
                                Rectangle { width: parent.width * gauge.info.pct / 100; height: 3; radius: 1.5; color: Theme.white }
                            }
                            Small { visible: text !== ""; x: 10; y: 37; width: parent.width - 20; height: 15; text: gauge.info.detail }
                        }
                    }
                    Component {
                        id: entry
                        Hit {
                            id: line
                            readonly property var e: row.modelData
                            readonly property bool marked: !!e && e.buttonType !== QsMenuButtonType.None
                            enabled: !!e && e.enabled
                            onClicked: win.activate(e)
                            Mark {
                                visible: line.marked
                                anchors { left: parent.left; leftMargin: 11; verticalCenter: parent.verticalCenter }
                                type: line.e ? line.e.buttonType : QsMenuButtonType.None
                                check: line.e ? line.e.checkState : Qt.Unchecked
                                dim: !line.enabled
                            }
                            IconImage {
                                visible: !!line.e && line.e.icon !== ""
                                anchors { left: parent.left; leftMargin: line.marked ? 34 : 10; verticalCenter: parent.verticalCenter }
                                implicitSize: 16
                                source: line.e ? line.e.icon : ""
                            }
                            Label {
                                anchors {
                                    left: parent.left; leftMargin: 10 + (line.e ? Math.max(win.page.lead, win.leadOf(line.e)) : 0)
                                    right: parent.right; rightMargin: arrow.visible ? 30 : 10
                                    verticalCenter: parent.verticalCenter
                                }
                                text: line.e ? TrayJs.clean(line.e.text) : ""
                                color: line.enabled ? Theme.grayLight : Theme.grayMid
                            }
                            Label {
                                id: arrow
                                visible: !!line.e && line.e.hasChildren
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                text: Theme.glyph.right; font.pixelSize: Theme.small; color: Theme.grayMid
                            }
                        }
                    }
                }
            }
        }
    }
}
