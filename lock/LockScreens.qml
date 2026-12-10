import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.services

// The lock's windows: the session lock's surfaces, and the cover, an
// overlay that fades the wallpaper in over the live desktop before the lock
// is taken and out again after it's dropped. State is services/Lock.
Scope {
    id: root

    property string wallpaper: ""
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/wallpaper-rotation/current.txt"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const path = text().trim();
            if (path) root.wallpaper = path;
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: Lock.sessionLocked
        onSecureStateChanged: Lock.secure = secure

        WlSessionLockSurface {
            id: surface
            color: Theme.frame

            LockView {
                anchors.fill: parent
                mode: "lock"
                wallpaper: root.wallpaper
                primary: Shell.screenName === "" || Shell.screenName === surface.screen?.name
                focus: true
                Keys.onPressed: e => { Lock.key(e); e.accepted = true; }
                Component.onCompleted: forceActiveFocus()
            }
        }
    }

    Variants {
        model: Quickshell.screens
        LazyLoader {
            required property ShellScreen modelData
            active: Lock.coverShown

            PanelWindow {
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "d3hud-lock"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                LockView {
                    anchors.fill: parent
                    mode: Lock.coverMode
                    wallpaper: root.wallpaper
                    primary: Shell.screenName === "" || Shell.screenName === modelData.name
                }
            }
        }
    }

    // lock.sh: qs ipc -c d3hud call lock lock|now|isLocked
    IpcHandler {
        target: "lock"
        function lock(): void { Lock.lock(false); }
        function now(): void { Lock.lock(true); }
        function isLocked(): bool { return Lock.secure; }
    }
}
