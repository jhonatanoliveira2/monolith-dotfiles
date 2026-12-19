import QtQuick
import "../core"
import "../components"
import "../services"

// Sidebar (profile, search, pages) and the page area. The structure and the logic are shared; the two looks
// differ where they should: the default theme slides a soft selection plate between pages and fades a page
// in; the Nothing theme lights an LED next to the page, shows the page number in dot-matrix and reveals a
// page in steps, like its other surfaces. The page column keeps a readable width on large windows.
Rectangle {
    id: app
    property string page: Popups.appPage
    property string query: ""
    readonly property bool searching: query.trim().length > 0
    readonly property var results: searching ? Registry.search(query) : []
    readonly property bool nothing: Theme.nothing
    readonly property bool wide: width >= 1200
    readonly property int pageIndex: Registry.pages.findIndex(x => x.id === page)

    color: Theme.panelBg
    border.width: 1
    border.color: Theme.line
    focus: true
    function back() { if (searching) { query = ""; input.text = "" } else Popups.closeApp() }
    Keys.onEscapePressed: back()
    Shortcut { sequence: "Ctrl+F"; onActivated: input.forceActiveFocus() }
    Component.onCompleted: { input.forceActiveFocus(); Sys.refresh() }

    function pageFile(p) {
        return ({ system: "PageSystem", display: "PageDisplay", audio: "PageAudio", mic: "PageMic", notifications: "PageNotifications",
                  power: "PagePower", storage: "PageStorage", bluetooth: "PageBluetooth", network: "PageNetwork", update: "PageUpdate",
                  appearance: "PageAppearance", themes: "PageThemes", profile: "PageProfile", bar: "PageBar", input: "PageInput", widgets: "PageWidgets" })[p]
    }
    function go(p) { query = ""; input.text = ""; page = p }
    // a page that is not available here (e.g. Power on a desktop) falls back to System
    onPageChanged: { if (!Registry.pages.some(x => x.id === page)) page = "system"; pageFlick.contentY = 0; reveal.restart() }
    onSearchingChanged: { pageFlick.contentY = 0; reveal.restart() }

    // page change: 0 -> 1. Default: a short fade and lift; Nothing: four steps, no lift
    property real t: 1
    NumberAnimation { id: reveal; target: app; property: "t"; from: 0; to: 1
                      duration: Theme.dur(app.nothing ? 200 : 240); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }

    Rectangle {
        id: side
        width: app.wide ? 248 : 224
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
        color: app.nothing ? "transparent" : Qt.rgba(0, 0, 0, 0.35)
        Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.line }

        // profile (or the MONOLITH logo); a click opens the Profile page
        Item {
            id: logo
            x: 16; y: 16; width: parent.width - 32; height: 40
            Avatar { id: av; width: 36; height: 36; anchors.verticalCenter: parent.verticalCenter; source: Profile.avatar; initial: Profile.initial }
            Column {
                anchors { left: av.right; leftMargin: 10; right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 1
                Txt { width: parent.width; text: Profile.name; color: Theme.white; font.pixelSize: 14 }
                Txt { width: parent.width; text: Profile.subtitle; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: app.go("profile") }
        }

        Rectangle {
            id: box
            anchors { left: parent.left; right: parent.right; top: logo.bottom; margins: 14; topMargin: 14 }
            height: 34
            radius: app.nothing ? height / 2 : Theme.radius
            color: app.nothing ? "transparent" : Theme.tint(0.04)
            border.width: 1; border.color: input.activeFocus ? Theme.white : Theme.line
            Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
            Txt { id: mag; x: app.nothing ? 12 : 9; width: 16; height: parent.height; text: String.fromCodePoint(0xf002); color: Theme.grayMid }
            TextInput {
                id: input
                anchors { left: mag.right; leftMargin: 4; right: parent.right; rightMargin: 10; top: parent.top; bottom: parent.bottom }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.white; font.family: Theme.font; font.pixelSize: Theme.small + 1; font.bold: true
                clip: true; selectByMouse: true
                onTextChanged: app.query = text
                Keys.onEscapePressed: app.back()
                Txt { visible: input.text === ""; anchors.fill: parent; text: Labels.t("searchPh"); color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
            }
        }

        Flickable {
            id: navFlick
            anchors { left: parent.left; right: parent.right; top: box.bottom; topMargin: 12; bottom: parent.bottom; bottomMargin: 8 }
            contentHeight: nav.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Item {
                width: navFlick.width
                height: nav.implicitHeight
                // the selection: one plate that moves to the selected page (default theme), or an outline that
                // jumps there with its LED lit (Nothing theme)
                Rectangle {
                    id: plate
                    readonly property Item target: navRep.count > 0 && app.pageIndex >= 0 ? navRep.itemAt(app.pageIndex) : null
                    visible: !app.searching && target !== null
                    x: 10; width: parent.width - 20; height: target ? target.height : 0
                    y: target ? target.y : 0
                    radius: app.nothing ? height / 2 : Theme.radius
                    color: app.nothing ? "transparent" : Theme.tint(0.09)
                    border.width: app.nothing ? 1 : 0; border.color: Theme.grayMid
                    Behavior on y { enabled: !app.nothing
                                    NumberAnimation { duration: Theme.dur(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
                    Rectangle { visible: !app.nothing; x: 0; width: 3; height: parent.height - 14; anchors.verticalCenter: parent.verticalCenter; radius: 1.5; color: Theme.white }
                }
                Column {
                    id: nav
                    width: parent.width
                    Repeater {
                        id: navRep
                        model: Registry.pages
                        delegate: Item {
                            id: item
                            required property var modelData
                            required property int index
                            readonly property bool sel: !app.searching && app.page === modelData.id
                            width: nav.width; height: 36
                            Rectangle { x: 10; width: parent.width - 20; height: parent.height; radius: app.nothing ? height / 2 : Theme.radius
                                        color: navMouse.pressed ? Theme.pressed : navMouse.containsMouse && !item.sel ? Theme.hover : "transparent"
                                        Behavior on color { ColorAnimation { duration: Theme.dur(100) } } }
                            Led { visible: app.nothing; x: 22; width: 6; height: 6; anchors.verticalCenter: parent.verticalCenter; lit: item.sel }
                            Txt {
                                id: navIc
                                visible: !app.nothing
                                x: 24; width: 20; anchors.verticalCenter: parent.verticalCenter
                                text: String.fromCodePoint(item.modelData.glyph); font.pixelSize: 15
                                color: item.sel ? Theme.white : Theme.grayMid
                            }
                            Txt {
                                anchors { left: parent.left; leftMargin: app.nothing ? 38 : 52; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                                text: Labels.t("page_" + item.modelData.id)
                                color: item.sel ? Theme.white : navMouse.containsMouse ? Theme.grayLight : app.nothing ? Theme.grayMid : Theme.grayLight
                                font.bold: !app.nothing
                                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                            }
                            MouseArea { id: navMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.go(item.modelData.id) }
                        }
                    }
                }
            }
        }
        HoverScrollBar { flick: navFlick }
    }

    Item {
        id: area
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        readonly property int pad: app.wide ? 36 : 22
        readonly property int colWidth: Math.min(area.width - 2 * pad, 920)

        Item {
            id: head
            height: app.nothing ? 72 : 64
            anchors { left: parent.left; right: parent.right; top: parent.top }
            Txt {
                id: title
                x: area.pad; height: parent.height
                font.family: Theme.fontSans
                font.pixelSize: app.nothing ? 26 : 20
                font.weight: app.nothing ? Font.Light : Font.DemiBold
                font.bold: false
                color: Theme.white
                text: app.searching ? Labels.t("results") + " (" + app.results.length + ")" : Labels.t("page_" + app.page)
            }
            // Nothing: the page's number in the dot-matrix face, like the theme's counters
            Txt {
                visible: app.nothing && !app.searching && app.pageIndex >= 0
                anchors { right: close.left; rightMargin: 18; verticalCenter: parent.verticalCenter }
                font.family: Theme.fontDot; font.pixelSize: 22; font.bold: false
                color: Theme.grayMid
                text: String(app.pageIndex + 1).padStart(2, "0") + "/" + String(Registry.pages.length).padStart(2, "0")
            }
            Btn { id: close; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } compact: true; text: Theme.glyph.close; onActivated: Popups.closeApp() }
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.line }
        }

        Flickable {
            id: pageFlick
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom }
            contentHeight: content.implicitHeight + 2 * 20
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: content
                x: Math.round((pageFlick.width - width) / 2)
                y: 20 + (app.nothing ? 0 : (1 - app.t) * 10)
                width: area.colWidth
                spacing: 8
                opacity: app.nothing ? Math.ceil(app.t * 4) / 4 : app.t

                // search results
                Column {
                    visible: app.searching
                    width: parent.width; spacing: 4
                    Txt { visible: app.results.length === 0; text: Labels.t("noResults"); color: Theme.grayMid }
                    Repeater {
                        model: app.results
                        delegate: SettingRow { required property var modelData; entry: modelData; crumb: true; width: content.width
                            MouseArea { anchors.fill: parent; z: -1; onClicked: app.go(modelData.page) } }
                    }
                }

                // regular page
                // pages with their own file; the size is reset explicitly so a previous page never leaves a gap
                Loader {
                    active: !!app.pageFile(app.page)
                    visible: active && !app.searching
                    width: parent.width
                    height: active && item ? item.implicitHeight : 0
                    source: active ? app.pageFile(app.page) + ".qml" : ""
                }
                EntryList { visible: !app.searching && !app.pageFile(app.page); page: app.page }
            }
        }
        HoverScrollBar { flick: pageFlick; anchors.rightMargin: 4 }
    }
}
