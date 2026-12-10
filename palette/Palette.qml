import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.UPower
import qs.config
import qs.components
import qs.services

// One box for everything: apps by default (commands that match what you type
// come along too), clipboard history in `clip` mode (or a leading "v "), and
// only commands in `cmd` mode (or a leading ">").
// Tab cycles modes. Keyboard only: a click outside just closes it. Drawn like
// the HUD: a frame-black box with the window radius, the modes as tags in its
// top edge, a prompt, and an accent edge on the current row.
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    readonly property bool mine: Shell.screenName === "" || Shell.screenName === modelData.name
    readonly property bool want: Shell.paletteOpen && mine
    property real t: want ? 1 : 0
    Behavior on t { NumberAnimation { duration: win.want ? 260 : 160; easing.type: win.want ? Easing.OutCubic : Easing.InCubic } }

    visible: want || t > 0.001
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "d3hud-palette"
    WlrLayershell.keyboardFocus: want ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onWantChanged: {
        if (!want) return;
        input.text = Shell.paletteSeed;
        Shell.paletteSeed = "";
        input.cursorPosition = input.text.length;
        list.currentIndex = 0;
        if (Shell.paletteMode === "clip") Clip.refresh();
        input.forceActiveFocus();
    }

    readonly property string mode: {
        if (input.text.startsWith(">")) return "cmd";
        if (input.text.startsWith("v ")) return "clip";
        return Shell.paletteMode;
    }
    readonly property string query: input.text.replace(/^(>|v )\s*/, "").trim()

    Connections {
        target: Shell
        function onPaletteType(text) { if (win.want) input.insert(input.cursorPosition, text); }
    }

    function close() { Shell.paletteOpen = false; }
    function flash(icon, text) { Shell.show({ kind: "info", icon: icon, text: text, ms: 1600 }); }

    readonly property var commands: [
        { title: Networking.wifiEnabled ? "Turn Wi-Fi off" : "Turn Wi-Fi on", icon: Icons.wifi, run: () => Networking.wifiEnabled = !Networking.wifiEnabled },
        { title: "Open network sign-in", icon: Icons.wifi, run: () => Portal.open() },
        { title: "Toggle Bluetooth", icon: Icons.bluetooth, run: () => { if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled; } },
        { title: Caffeine.on ? "Caffeine off" : "Caffeine on", icon: Icons.caffeine, run: () => Caffeine.toggle() },
        { title: "Performance mode", icon: Icons.performance, run: () => PowerProfiles.profile = PowerProfile.Performance, hide: !PowerProfiles.hasPerformanceProfile },
        { title: "Power saver mode", icon: Icons.powerSave, run: () => PowerProfiles.profile = PowerProfile.PowerSaver },
        { title: Stopwatch.running ? "Pause stopwatch" : "Start stopwatch", icon: Icons.timer, run: () => Stopwatch.toggle() },
        { title: "Reset stopwatch", icon: Icons.reset, run: () => Stopwatch.reset(), hide: !Stopwatch.active },
        { title: "Screenshot", icon: Icons.camera, run: () => Quickshell.execDetached(["niri", "msg", "action", "screenshot"]) },
        { title: Recorder.recording ? "Stop recording" : "Record screen", icon: Icons.record, run: () => Recorder.toggle() },
        { title: "Record a region", icon: Icons.record, run: () => Recorder.startRegion(), hide: Recorder.recording },
        { title: Notifs.dnd ? "Turn off do not disturb" : "Do not disturb", icon: Icons.bellSlash, run: () => Notifs.dnd = !Notifs.dnd },
        { title: "Clear notifications", icon: Icons.trash, run: () => Notifs.clearAll() },
        { title: Osd.muted ? "Unmute" : "Mute", icon: Icons.speakerX, run: () => Osd.toggleMute() },
        { title: Osd.micMuted ? "Unmute mic" : "Mute mic", icon: Icons.micSlash, run: () => Osd.toggleMicMute() },
        { title: "Next wallpaper", icon: Icons.image, run: () => Shell.spawn([Quickshell.env("HOME") + "/.local/bin/wallpaper-rotate.py", "--next"]) },
        { title: "Lock", icon: Icons.lock, run: () => Shell.spawn([Quickshell.env("HOME") + "/.local/bin/lock.sh"]) },
        { title: "Suspend", icon: Icons.moon, run: () => Quickshell.execDetached(["systemctl", "suspend"]) },
        { title: "Reload shell", icon: Icons.sparkle, run: () => Quickshell.reload(false) }
    ].concat(Drives.drives.map(d => ({ title: (d.optical && !d.hasMedia ? "Open " : "Eject ") + d.name, icon: "⏏", run: () => Drives.eject(d) })))

    readonly property var results: {
        const q = query.toLowerCase();
        if (mode === "cmd")
            return commands.filter(c => !c.hide && c.title.toLowerCase().includes(q)).map(c => ({ title: c.title, glyph: c.icon, run: c.run }));
        if (mode === "clip")
            return Clip.entries.filter(e => !q || e.preview.toLowerCase().includes(q)).slice(0, 60).map(e => ({
                title: e.preview.replace(/\s+/g, " "), glyph: e.isImage ? Icons.image : Icons.clipboard, thumb: e.thumb,
                sub: e.isImage ? "image" : "", clip: e,
                run: () => { Clip.copy(e.id); win.flash(Icons.clipboard, "Copied"); }
            }));
        const apps = Apps.query(query).map(a => ({
            title: a.name, sub: a.genericName || a.comment || "",
            art: Quickshell.iconPath(a.icon, true), glyph: Icons.apps,
            run: () => Apps.launch(a)
        }));
        if (q.length < 2) return apps;
        // Commands answer plain typing too, so "res" finds Reset stopwatch
        // without the > prefix: a command whose word starts with what you
        // typed goes above the apps, a looser match below them.
        const cmds = commands.filter(c => !c.hide).map(c => ({ title: c.title, glyph: c.icon, sub: "command", run: c.run, t: c.title.toLowerCase() }));
        const strong = cmds.filter(c => c.t.split(/\s+/).some(w => w.startsWith(q)));
        const weak = cmds.filter(c => !strong.includes(c) && c.t.includes(q));
        return strong.concat(apps, weak);
    }

    function activate(i) {
        const r = results[i];
        if (!r) return;
        close();
        r.run();
    }

    MouseArea { anchors.fill: parent; onClicked: win.close() }

    Item {
        id: card
        // Once this window has the keyboard, the HUD it was handed over from can go.
        readonly property bool hasKeys: win.want && Window.active
        onHasKeysChanged: if (hasKeys) Shell.hudOpen = false
        readonly property int rows: Math.min(win.results.length, 9)
        x: (win.width - width) / 2
        y: win.height * 0.16 - 12 * (1 - win.t)
        width: 640
        height: 66 + rows * 40 + (rows ? 12 : 0) + 40
        opacity: win.t
        Behavior on height { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: Theme.windowRadius
            color: Theme.frame
            border.width: 1
            border.color: Theme.inkFaint
        }

        // modes, as tags set into the top edge
        Row {
            x: 22; y: -(Theme.sizeLabel + 8) / 2
            spacing: 6
            Repeater {
                model: [["apps", "apps"], ["clip", "clipboard"], ["cmd", "commands"]]
                Rectangle {
                    required property var modelData
                    readonly property bool on: win.mode === modelData[0]
                    width: tagText.implicitWidth + 12; height: Theme.sizeLabel + 8
                    color: on ? Theme.accent : Theme.frame
                    border.width: on ? 0 : 1
                    border.color: Theme.inkFaint
                    Text {
                        id: tagText
                        anchors.centerIn: parent
                        text: parent.modelData[1]
                        color: parent.on ? Theme.accentInk : Theme.inkDim
                        font.family: Theme.mono; font.pixelSize: Theme.sizeLabel; font.weight: Font.Bold
                    }
                }
            }
        }

        // the prompt
        Text {
            id: prompt
            x: 24; y: 22
            text: ">"
            color: Theme.accent
            font.family: Theme.mono; font.pixelSize: 20; font.weight: Font.Bold
        }
        TextInput {
            id: input
            anchors.left: prompt.right; anchors.leftMargin: 12
            anchors.right: parent.right; anchors.rightMargin: 24
            anchors.verticalCenter: prompt.verticalCenter
            color: Theme.ink
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentInk
            font.family: Theme.mono
            font.pixelSize: 20
            onTextChanged: list.currentIndex = 0
            // a block cursor that blinks like a terminal's
            cursorDelegate: Rectangle {
                width: 11
                color: Theme.accent
                SequentialAnimation on opacity {
                    running: input.activeFocus; loops: Animation.Infinite
                    PauseAnimation { duration: 530 }
                    PropertyAction { value: 0 }
                    PauseAnimation { duration: 530 }
                    PropertyAction { value: 1 }
                }
            }
            Text {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === ""
                text: win.mode === "clip" ? "search clipboard history" : win.mode === "cmd" ? "run a command" : "search apps · v clipboard · > commands"
                color: Theme.inkFaint
                font.family: Theme.mono; font.pixelSize: 20
            }
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) win.close();
                else if (e.key === Qt.Key_Down || (e.key === Qt.Key_J && e.modifiers & Qt.ControlModifier)) list.incrementCurrentIndex();
                else if (e.key === Qt.Key_Up || (e.key === Qt.Key_K && e.modifiers & Qt.ControlModifier)) list.decrementCurrentIndex();
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.activate(list.currentIndex);
                else if (e.key === Qt.Key_Tab) {
                    const order = ["apps", "clip", "cmd"];
                    Shell.paletteMode = order[(order.indexOf(win.mode) + 1) % 3];
                    input.text = "";
                    if (Shell.paletteMode === "clip") Clip.refresh();
                } else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && e.modifiers & Qt.ShiftModifier && win.mode === "clip") {
                    const r = win.results[list.currentIndex];
                    if (r) Clip.remove(r.clip.id);
                } else return;
                e.accepted = true;
            }
        }

        Rectangle { x: 16; y: 62; width: parent.width - 32; height: 1; color: Theme.inkFaint; visible: card.rows > 0 }

        ListView {
            id: list
            x: 16; y: 72
            width: parent.width - 32
            height: card.rows * 40
            clip: true
            model: win.results
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds
            interactive: false
            highlight: Rectangle {
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                Rectangle { x: 0; y: 6; width: 3; height: parent.height - 12; color: Theme.accent }
            }
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool sel: ListView.isCurrentItem
                width: ListView.view.width
                height: 40

                Item {
                    id: lead
                    anchors.left: parent.left; anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 22
                    IconImage { anchors.fill: parent; source: row.modelData.art || ""; visible: !!row.modelData.art }
                    Image {
                        anchors.fill: parent
                        visible: !!row.modelData.thumb
                        source: row.modelData.thumb ? "file://" + row.modelData.thumb : ""
                        fillMode: Image.PreserveAspectCrop; asynchronous: true
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: !row.modelData.art && !row.modelData.thumb
                        icon: row.modelData.glyph || ""
                        size: 16
                        color: row.sel ? Theme.accent : Theme.inkDim
                    }
                }
                Text {
                    anchors.left: lead.right; anchors.leftMargin: 14
                    anchors.right: sub.left; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: row.modelData.title
                    color: Theme.ink
                    font.family: Theme.mono; font.pixelSize: Theme.sizeText
                    font.weight: row.sel ? Font.Bold : Font.Normal
                }
                Text {
                    id: sub
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 220)
                    elide: Text.ElideRight
                    text: row.modelData.sub || ""
                    color: Theme.inkDim
                    font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
                }
            }
        }

        // footer: how many, and the keys
        Text {
            x: 24
            anchors.bottom: parent.bottom; anchors.bottomMargin: 13
            text: win.results.length ? (list.currentIndex + 1) + "/" + win.results.length : "no matches"
            color: Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 24
            anchors.bottom: parent.bottom; anchors.bottomMargin: 13
            spacing: 18
            Repeater {
                model: [["↑ ↓", "select"], ["enter", win.mode === "clip" ? "copy" : "run"]]
                    .concat(win.mode === "clip" ? [["⇧⌫", "remove"]] : [])
                    .concat([["tab", "mode"], ["esc", "close"]])
                Row {
                    required property var modelData
                    spacing: 6
                    Text { text: modelData[0]; color: Theme.ink; font.family: Theme.mono; font.pixelSize: Theme.sizeLabel; font.weight: Font.Bold }
                    Text { text: modelData[1]; color: Theme.inkDim; font.family: Theme.mono; font.pixelSize: Theme.sizeLabel }
                }
            }
        }

        // swallows hover, clicks and the wheel, so the mouse never moves the
        // selection
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onWheel: e => e.accepted = true
        }
    }
}
