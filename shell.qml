//@ pragma IconTheme breeze-dark
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs.config
import qs.services
import qs.island
import qs.hud
import qs.palette
import qs.corners
import qs.lock
import qs.touchbar

// Entry point: the per-screen windows, the IPC handler, and the glue that turns
// service events into island toasts.
ShellRoot {
    Variants { model: Quickshell.screens; Island {} }
    Variants { model: Quickshell.screens; Hud {} }
    Variants { model: Quickshell.screens; Palette {} }
    Variants { model: Quickshell.screens; Corners {} }
    LockScreens {}
    TouchBar {}

    // Marks every paired Bluetooth device trusted, so input devices connect
    // without a BlueZ agent.
    Variants {
        model: Bluetooth.devices.values
        QtObject {
            required property var modelData
            readonly property bool untrusted: modelData.paired && !modelData.trusted
            function trust() { if (untrusted) modelData.trusted = true; }
            onUntrustedChanged: Qt.callLater(trust)
            Component.onCompleted: trust()
        }
    }

    // niri binds call these: qs ipc -c d3hud call d3hud <function> [arg]
    IpcHandler {
        target: "d3hud"
        function hud(): void { Shell.toggleHud(); }
        // open the HUD on one item: stopwatch media volume brightness wifi bt
        // power caffeine dnd notifs system drives eject
        function hudAt(item: string): void { Shell.openHudAt(item); }
        function launcher(): void { Shell.openPalette("apps"); }
        function clipboard(): void { Shell.openPalette("clip"); }
        function commands(): void { Shell.openPalette("cmd"); }
        function stopwatch(action: string): void {
            if (action === "reset") Stopwatch.reset();
            else Stopwatch.toggle();
        }
        function record(mode: string): void {
            if (Recorder.recording) Recorder.stop();
            else if (mode === "region") Recorder.startRegion();
            else Recorder.startScreen();
        }
        // ask-root sets this right before run0: the why under the password prompt
        function authReason(text: string): void { Auth.setReason(text); }
        function locked(pid: int): void { Shell.lockedBy(pid); }
        function jobDone(cmd: string, secs: int, code: int, pid: int): void { Shell.jobDone(cmd, secs, code, pid); }
        function toast(text: string): void { Shell.show({ kind: "info", icon: Icons.sparkle, text: text, ms: 2500 }); }
    }

    Connections {
        target: Notifs
        function onArrived(entry) {
            if (Notifs.dnd || Shell.hudOpen) return;
            Shell.show({ kind: "notif", entry: entry, ms: entry.urgency === 2 ? 12000 : 5500 });
        }
    }
    Connections {
        target: Osd
        function onVolumeShown() {
            if (Shell.barDragging) return;
            Shell.show({ kind: "osd", ms: 1400, name: "vol", value: Osd.volume, off: Osd.muted,
                icon: Osd.muted ? Icons.speakerX : Osd.volume > 0.5 ? Icons.speakerHigh : Icons.speakerLow });
        }
        function onMicShown() {
            Shell.show({ kind: "osd", ms: 1400, name: "mic", value: Osd.micVolume, off: Osd.micMuted, icon: Osd.micMuted ? Icons.micSlash : Icons.mic });
        }
        function onBrightnessShown() {
            if (Shell.barDragging) return;
            Shell.show({ kind: "osd", ms: 1400, name: "bri", value: Osd.brightness, off: false, icon: Osd.brightness > 0.5 ? Icons.sun : Icons.sunDim });
        }
    }
    Connections {
        target: Portal
        function onNeedsSignIn() { Shell.show({ kind: "info", icon: Icons.wifi, text: "sign in to " + Portal.network, ms: 4000 }); }
        function onSignedIn() { Shell.show({ kind: "info", icon: Icons.wifi, text: Portal.network + " · online", ms: 2500 }); }
    }
    Connections {
        target: Media
        function onTrackChanged() {
            if (Shell.hudOpen) return;
            const p = Media.player;
            Shell.show({ kind: "media", ms: 3500, title: p.trackTitle, artist: p.trackArtist, art: p.trackArtUrl });
        }
    }
}
