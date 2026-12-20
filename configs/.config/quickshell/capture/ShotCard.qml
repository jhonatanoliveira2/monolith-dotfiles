import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../core"
import "../services"
import "../components"
import "../dash"

// What follows a capture, on the monitor it came from (services/Capture.qml): the timer's countdown over the
// selection, a short flash around what was captured (red, outside the region, for a recording), and a card in
// the corner with the picture (or the video), its size and actions: open, edit, copy the path, delete. The card
// leaves by itself after Settings > Capture > card time (not while the pointer is on it); clicking the picture
// opens the editor. It replaces the toast screenshots used to raise (`qs ipc call screenshot notify` shows it too).
// Clicks pass through everything but the card.
PanelWindow {
    id: win
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "qs-capture"
    mask: Capture.cardShown ? cardRegion : emptyRegion
    Region { id: cardRegion; item: card }
    Region { id: emptyRegion }

    // ── countdown ──
    Item {
        visible: Capture.countdown > 0 && Capture.countRect !== null
        readonly property var r: Capture.countRect || ({ x: 0, y: 0, width: 0, height: 0 })
        x: r.x; y: r.y; width: r.width; height: r.height
        Rectangle {
            anchors.centerIn: parent
            width: 132; height: 132
            radius: Theme.nothing ? 66 : Theme.menuRadius
            color: Theme.nothing ? "#000000" : Theme.panelBg
            border.width: 1
            border.color: Theme.nothing ? Nothing.line : Theme.line
            DotText { anchors.centerIn: parent; text: Capture.countdown; font.pixelSize: Theme.nothing ? 64 : 48 }
        }
    }

    // ── flash ──
    Rectangle {
        id: flash
        readonly property var r: Capture.cardRect || ({ x: 0, y: 0, width: 0, height: 0 })
        readonly property real o: Capture.cardRec ? 4 : 0
        visible: Capture.flashing && Capture.cardRect !== null
        x: r.x - o; y: r.y - o
        width: r.width + o * 2; height: r.height + o * 2
        color: Capture.cardRec ? "transparent" : Palettes.alpha("#ffffff", 0.14)
        border.width: 2
        border.color: Capture.cardRec ? Capture.recColor : (Theme.nothing ? "#ffffff" : Theme.foreground)
        NumberAnimation on opacity { id: fade; from: 1; to: 0; duration: 800; easing.type: Easing.OutQuad; running: false }
        Connections { target: Capture; function onCardSerialChanged() { fade.restart() } }
        Component.onCompleted: fade.restart()
    }

    // ── card ──
    readonly property int padRight: 24 + (Settings.barPosition === "right" ? Theme.barThickness : Theme.frameEdge)
    readonly property int padBottom: 24 + (Settings.barPosition === "bottom" ? Theme.barThickness : Theme.frameEdge)
    Rectangle {
        id: card
        property real t: 0
        Component.onCompleted: t = Qt.binding(() => Capture.cardShown ? 1 : 0)
        Behavior on t { NumberAnimation { duration: Theme.dur(260); easing.type: Easing.OutCubic } }
        visible: t > 0
        opacity: t
        width: 344
        height: col.height + 28
        x: win.width - win.padRight - width + 40 * (1 - t)
        y: win.height - win.padBottom - height
        radius: Theme.nothing ? 28 : Theme.menuRadius
        color: Theme.nothing ? "#0d0d0d" : Theme.panelBg
        border.width: 1
        border.color: Theme.nothing ? Palettes.alpha("#ffffff", 0.08) : Theme.line
        HoverHandler { id: hov }
        Timer {
            id: life
            interval: Math.max(1, Settings.captureCard) * 1000
            running: Capture.cardShown && !hov.hovered
            onTriggered: Capture.hideCard()
        }
        Connections { target: Capture; function onCardSerialChanged() { life.restart() } }

        Column {
            id: col
            x: 14; y: 14
            width: parent.width - 28
            spacing: 12
            ClippingRectangle {
                width: parent.width; height: 176
                radius: Theme.nothing ? 16 : Theme.radius
                color: Theme.nothing ? "#1a1a1a" : Theme.background
                Image {
                    anchors.fill: parent
                    visible: Capture.cardKind === "image"
                    source: Capture.cardShown && Capture.cardKind === "image" ? "file://" + Capture.cardPath : ""
                    sourceSize: Qt.size(632, 352)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    visible: Capture.cardKind === "video"
                    text: ""
                    color: Theme.grayLight
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 40
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: Capture.cardKind === "image"
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Capture.openEditor(Capture.cardPath)
                }
            }
            Item {
                width: parent.width; height: Math.max(dims.height, 18)
                DotText { id: dims; x: 4; visible: text !== ""; text: Capture.cardDims; font.pixelSize: Theme.nothing ? 26 : 16 }
                Caption { anchors.right: parent.right; anchors.rightMargin: 4; anchors.bottom: parent.bottom; text: Capture.cardWhat }
            }
            Caption {
                x: 4
                width: parent.width - 8
                text: (Capture.cardKind === "image" && Settings.captureCopy ? Strings.t("capCopied") + " · " : "") + Capture.cardPath.split("/").pop()
                color: Theme.grayMid
                font.pixelSize: 10
            }
            Grid {
                id: actions
                columns: 2
                spacing: 6
                readonly property real cell: (col.width - spacing) / 2
                CardAction { text: Strings.t("capOpen"); onClicked: Capture.openFile(Capture.cardPath) }
                CardAction { enabled: Capture.cardKind === "image"; opacity: enabled ? 1 : 0.35; text: Strings.t("capEdit"); onClicked: Capture.openEditor(Capture.cardPath) }
                CardAction { text: Strings.t("capCopyPath"); onClicked: Capture.copyPath(Capture.cardPath) }
                CardAction {
                    id: del
                    property bool armed: false
                    text: armed ? Strings.t("capDeleteAgain") : Strings.t("capDelete")
                    danger: armed
                    onClicked: { if (armed) Capture.remove(Capture.cardPath); else { armed = true; disarm.restart() } }
                    Timer { id: disarm; interval: 2500; onTriggered: del.armed = false }
                }
            }
        }
    }

    component CardAction: Rectangle {
        id: act
        property string text: ""
        property bool danger: false
        signal clicked
        width: actions.cell
        height: 28
        radius: Theme.nothing ? 14 : Theme.radius
        color: am.containsMouse ? Theme.hover : "transparent"
        border.width: 1
        border.color: danger ? Capture.recColor : (Theme.nothing ? Palettes.alpha("#ffffff", 0.12) : Theme.line)
        Caption { id: lbl; anchors.centerIn: parent; width: Math.min(implicitWidth, act.width - 12); text: act.text; color: act.danger ? Capture.recColor : Theme.grayLight; font.pixelSize: 10 }
        MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: act.clicked() }
    }
}
