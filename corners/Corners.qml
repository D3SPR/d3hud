import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.config

// Rounded screen corners: black slivers in the output's four corners at
// Theme.windowRadius. Click-through, and hidden while a window is fullscreen.
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    readonly property var active: ToplevelManager.activeToplevel
    readonly property bool fullscreenHere: !!active && active.fullscreen
        && active.screens.some(s => s.name === modelData.name)

    visible: !fullscreenHere
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "d3hud-corners"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    // the screen minus a rounded rectangle of itself: only the corners fill
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "black"
            fillRule: ShapePath.OddEvenFill
            strokeColor: "transparent"
            strokeWidth: 0
            PathRectangle { x: 0; y: 0; width: win.width; height: win.height }
            PathRectangle { x: 0; y: 0; width: win.width; height: win.height; radius: Theme.windowRadius }
        }
    }
}
