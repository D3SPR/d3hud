pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// UI state: what's open, on which screen, and the island's toast queue.
Singleton {
    id: root

    property bool hudOpen: false
    property bool paletteOpen: false
    property string paletteMode: "apps" // apps | clip | cmd
    property string screenName: ""      // focused output when last summoned
    property string hudFocus: ""        // menu item to select when the HUD opens

    // A Touch Bar slider is under a finger: it shows its own level.
    property bool barDragging: false

    // True while either lock screen is up: D3HUD's (Lock.busy) or hyprlock
    // (its pid, reported by lock.sh; a restart of D3HUD finds it by name).
    readonly property bool locked: lockWait.running || Lock.busy
    function lockedBy(pid) {
        if (lockWait.running) return;
        lockWait.command = ["waitpid", String(pid)];
        lockWait.running = true;
    }
    Process {
        id: lockWait
        command: ["sh", "-c", 'p=$(pidof -s hyprlock) && exec waitpid "$p"']
        running: true
    }

    // zsh reports commands that ran long (home/.zshrc).
    signal jobDone(string cmd, int secs, int code, int pid)

    // Island toasts. One at a time; notifications queue, while an OSD or a
    // track change replaces whatever of its own kind is showing.
    property var toast: null
    property var queue: []
    property bool hold: false

    // Starts a process through niri, in its own app-niri-*.scope like a keybind
    // spawn, so it outlives D3HUD restarting.
    function spawn(argv) {
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--"].concat(argv));
    }

    function _summon(fn) {
        focused.after = fn;
        focused.running = true;
    }

    function toggleHud() {
        if (hudOpen) { hudOpen = false; return; }
        _summon(() => { paletteOpen = false; hudOpen = true; });
    }

    function openHudAt(item) {
        hudFocus = "";
        hudFocus = item;
        if (!hudOpen) toggleHud();
    }

    function openPalette(mode) {
        if (paletteOpen && paletteMode === mode) { paletteOpen = false; return; }
        _summon(() => { paletteMode = mode; hudOpen = false; paletteOpen = true; });
    }

    // Typing in the HUD: hand over to the palette with what's been typed so far.
    // The HUD stays open, holding the keyboard, until the palette has it
    // (Palette closes the HUD then, or handoff does if it never comes); keys
    // typed in between are passed on through paletteType.
    property string paletteSeed: ""
    signal paletteType(string text)
    function typeIntoPalette(text) {
        if (paletteOpen) { paletteType(text); return; }
        paletteSeed = text;
        paletteMode = "apps";
        paletteOpen = true;
        handoff.restart();
    }
    Timer {
        id: handoff
        interval: 500
        onTriggered: if (root.paletteOpen) root.hudOpen = false
    }

    function closeAll() {
        hudOpen = false;
        paletteOpen = false;
    }

    function show(t) {
        t.ms = t.ms || 4000;
        if (toast && (t.kind === "osd" || t.kind === "media") && toast.kind === t.kind) {
            toast = t;
            toastTimer.restart();
            return;
        }
        if (t.kind === "osd" || t.kind === "media" || !toast) {
            if (toast && toast.kind === "notif") queue = [toast].concat(queue);
            toast = t;
            toastTimer.restart();
            return;
        }
        queue = queue.concat([t]);
    }

    function dismissToast() {
        if (queue.length) {
            toast = queue[0];
            queue = queue.slice(1);
            toastTimer.restart();
        } else {
            toast = null;
        }
    }

    Timer {
        id: toastTimer
        interval: root.toast ? root.toast.ms : 4000
        running: root.toast !== null && !root.hold
        onTriggered: root.dismissToast()
    }

    Process {
        id: focused
        property var after: null
        command: ["niri", "msg", "--json", "focused-output"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.screenName = JSON.parse(text).name || ""; } catch (e) {}
                if (focused.after) { focused.after(); focused.after = null; }
            }
        }
    }
}
