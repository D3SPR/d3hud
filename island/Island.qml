import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.components
import qs.services

// The island: one frame-black box at the top centre that only exists when
// there's something to say, drawn like the HUD. It morphs between states
// instead of swapping widgets.
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    anchors.top: true
    anchors.left: true
    anchors.right: true
    implicitHeight: 280   // room for the WHY box under a password prompt
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "d3hud-island"
    // Only a password prompt takes the keyboard, and only on the focused output.
    WlrLayershell.keyboardFocus: mode === "auth" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    readonly property bool mine: Shell.screenName === "" || Shell.screenName === modelData.name

    mask: Region { item: pill }

    // Highest priority first. The HUD and palette bloom out of this spot,
    // so the island steps aside while either is open - except for a root
    // password prompt, which closes them.
    readonly property string mode: {
        if (Auth.active && mine) return "auth";
        if (Shell.hudOpen || Shell.paletteOpen) return "idle";
        if (Shell.toast) return Shell.toast.kind;
        if (Stopwatch.active) return "watch";
        return "idle";
    }
    readonly property Item view: ({
        notif: notifView, media: mediaView, osd: osdView, info: infoView,
        watch: watchView, auth: authView
    })[mode] ?? null

    Item {
        id: pill

        readonly property bool shown: win.view !== null
        width: shown ? win.view.implicitWidth : 140
        height: shown ? win.view.implicitHeight : 10
        x: (win.width - width) / 2
        y: shown ? 8 : -14
        opacity: shown ? 1 : 0
        property real radius: Math.min(height / 2, Theme.windowRadius)
        clip: true

        Behavior on width { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }
        Behavior on height { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }
        Behavior on y { NumberAnimation { duration: Theme.base; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.base } }

        Rectangle {
            anchors.fill: parent
            radius: pill.radius
            color: Theme.frame
            border.width: 1
            border.color: Theme.inkFaint
        }

        HoverHandler {
            onHoveredChanged: Shell.hold = hovered && Shell.toast !== null
        }

        IslandNotif { id: notifView; active: win.mode === "notif" }
        IslandMedia { id: mediaView; active: win.mode === "media" }
        IslandOsd { id: osdView; active: win.mode === "osd" }
        IslandInfo { id: infoView; active: win.mode === "info" }
        IslandWatch { id: watchView; active: win.mode === "watch" }
        IslandAuth { id: authView; active: win.mode === "auth" }
    }

    AuthWhy {
        open: win.mode === "auth"
        x: (win.width - width) / 2
        y: pill.y + pill.height + 18
    }
}
