import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// The window of the shell's polkit agent (polkit/Polkit.qml): a compact surface centred on the focused monitor,
// over everything (layer-shell overlay), holding the keyboard while it is up. The dialog inside (logic, input,
// the theme's skin) is AuthDialog.qml.
PanelWindow {
    id: w
    required property var flow                // the agent's current AuthFlow (null once it ended)
    property bool leaving: false              // set by Polkit.qml when the flow ends: the skin plays its exit
    signal gone()

    screen: {
        const m = Hyprland.focusedMonitor
        return (m && Quickshell.screens.find(s => s.name === m.name)) || Quickshell.screens[0] || null
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: leaving ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "qs-polkit"
    implicitWidth: dialog.implicitWidth
    implicitHeight: dialog.implicitHeight

    AuthDialog {
        id: dialog
        anchors.fill: parent
        flow: w.flow
        leaving: w.leaving
        onGone: w.gone()
    }
}
