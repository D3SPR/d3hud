import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services

// The HUD as a frame: thick bands close in from the screen edges and leave
// the window you were using in the middle, cut out with niri's window radius.
// Each zone in the bands reads as one value and a label; detail waits until
// you step in.
//
//   top     clock + date | stopwatch | power
//   left    levels, drives (while plugged in)
//   right   inbox, machine
//   bottom  media | key prompts | link
//
// Typing anything hands over to the palette, already searching. Tab or arrows
// (or the mouse) move between zones, enter or space steps in (the rest dims,
// a popup opens into the window area if the zone has one), esc steps back,
// esc again closes. Inside a zone the keys are the same everywhere: arrows
// select and adjust, enter or space runs, backspace removes or resets.
// Nothing is focused on open, so nothing extra shows until you move.
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    readonly property bool mine: Shell.screenName === "" || Shell.screenName === modelData.name
    readonly property bool want: Shell.hudOpen && mine

    // 0 = no frame, 1 = frame fully closed in
    property real t: want ? 1 : 0
    Behavior on t { NumberAnimation { duration: win.want ? 380 : 220; easing.type: win.want ? Easing.OutQuint : Easing.InCubic } }
    readonly property real content: Math.max(0, Math.min(1, (t - 0.45) / 0.55))

    // zones settle in one after another
    property real enter: 0
    NumberAnimation { id: enterAnim; target: win; property: "enter"; from: 0; to: 1; duration: 600; easing.type: Easing.OutCubic }

    visible: want || t > 0.001
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "d3hud-hud"
    WlrLayershell.keyboardFocus: want ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onWantChanged: {
        Metrics.active = want;
        if (want) { enterAnim.restart(); body.forceActiveFocus(); Drives.refresh(); }
        else { entered = null; focusZone = null; }
    }

    // ---- focus ---------------------------------------------------------
    // clockwise from the top
    readonly property var zones: [watch, power, inbox, machine, link, media, drives, levels].filter(z => z.visible)
    property Item focusZone: null
    property Item entered: null

    Connections {
        target: Shell
        function onHudFocusChanged() {
            const alias = { volume: "levels", brightness: "levels", wifi: "link", bt: "link",
                            caffeine: "power", notifs: "inbox", dnd: "inbox", system: "machine",
                            eject: "drives", disc: "drives", usb: "drives" };
            const want = alias[Shell.hudFocus] || Shell.hudFocus;
            const z = win.zones.find(z => z.title.startsWith(want));
            if (z) { win.focusZone = z; win.entered = z.enterable ? z : null; }
        }
    }

    // nearest zone in a direction, by centre points; from nothing, the zone
    // on that side of the frame
    function moveFocus(dx, dy) {
        if (!focusZone) { focusZone = dx < 0 ? levels : dx > 0 ? inbox : dy < 0 ? watch : (media.visible ? media : link); return; }
        const c = z => ({ x: z.x + z.width / 2, y: z.y + z.height / 2 });
        const a = c(focusZone);
        let best = null, bestScore = Infinity;
        for (const z of zones) {
            if (z === focusZone) continue;
            const b = c(z), vx = b.x - a.x, vy = b.y - a.y;
            const along = dx ? vx * dx : vy * dy;
            if (along <= 1) continue;
            const across = dx ? Math.abs(vy) : Math.abs(vx);
            const score = along + across * 2;
            if (score < bestScore) { bestScore = score; best = z; }
        }
        if (best) focusZone = best;
    }
    function cycle(d) {
        const i = zones.indexOf(focusZone);
        focusZone = zones[i < 0 ? (d > 0 ? 0 : zones.length - 1) : (i + d + zones.length) % zones.length];
    }
    // the pointer only moves focus while you're not inside a zone
    function hover(z) { if (!entered) focusZone = z; }
    function step(z) {
        focusZone = z;
        entered = z.enterable ? z : null;
    }

    // ---- the frame -----------------------------------------------------
    Item {
        id: frame
        anchors.fill: parent

        readonly property real fullT: 108
        readonly property real fullS: 172
        readonly property real bandT: fullT * win.t
        readonly property real bandS: fullS * win.t

        // The bands are one shape: the screen with the window area cut out of
        // it (even-odd fill), so the cut-out's corners can take the window radius.
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Theme.frame
                fillRule: ShapePath.OddEvenFill
                strokeColor: "transparent"
                strokeWidth: 0
                PathRectangle { x: 0; y: 0; width: win.width; height: win.height }
                PathRectangle {
                    x: frame.bandS; y: frame.bandT
                    width: win.width - 2 * frame.bandS
                    height: win.height - 2 * frame.bandT
                    radius: Theme.windowRadius
                }
            }
        }
    }

    // click the window area: step out, or close
    MouseArea {
        anchors.fill: parent
        onClicked: { if (win.entered) win.entered = null; else Shell.hudOpen = false; }
    }

    Item {
        id: body
        anchors.fill: parent
        opacity: win.content
        focus: win.want

        readonly property real tb: frame.fullT   // top/bottom band
        readonly property real sb: frame.fullS   // side band
        readonly property real m: 46          // inset from the screen edge
        function rev(i) { return Math.max(0, Math.min(1, win.enter * 9 - i)); }
        function dim(z) { return win.entered !== null && win.entered !== z; }

        Keys.onPressed: e => {
            const k = e.key;
            // anything typed goes to the palette; only arrows and tab move here
            const typed = e.text.length > 0 && e.text.trim() !== "" && e.text.charCodeAt(0) >= 32
                && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
            if (win.entered) {
                if (k === Qt.Key_Escape) { win.entered = null; e.accepted = true; return; }
                if (win.entered.key(e)) { e.accepted = true; return; }
                if (typed) { Shell.typeIntoPalette(e.text); e.accepted = true; }
                return;
            }
            if (k === Qt.Key_Escape) { if (win.focusZone) win.focusZone = null; else Shell.hudOpen = false; }
            else if (k === Qt.Key_Tab) win.cycle(1);
            else if (k === Qt.Key_Backtab) win.cycle(-1);
            else if (k === Qt.Key_Left) win.moveFocus(-1, 0);
            else if (k === Qt.Key_Right) win.moveFocus(1, 0);
            else if (k === Qt.Key_Up) win.moveFocus(0, -1);
            else if (k === Qt.Key_Down) win.moveFocus(0, 1);
            else if ((k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) && win.focusZone && win.focusZone.enterable) win.entered = win.focusZone;
            else if (typed) Shell.typeIntoPalette(e.text);
            else return;
            e.accepted = true;
        }

        // ---- top ------------------------------------------------------
        Item {
            id: clockBox
            x: body.m
            y: (body.tb - height) / 2
            width: clockRow.implicitWidth + 20 + date.implicitWidth
            height: clockRow.implicitHeight
            opacity: body.rev(0) * (win.entered ? 0.3 : 1)
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }

            SystemClock { id: clock; precision: SystemClock.Seconds }

            Row {
                id: clockRow
                Repeater {
                    // the colon blinks like a cursor: hard on, hard off
                    model: [Qt.formatTime(clock.date, "HH"), ":", Qt.formatTime(clock.date, "mm")]
                    Text {
                        required property string modelData
                        required property int index
                        width: index === 1 ? implicitWidth * 0.62 : implicitWidth
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        opacity: index === 1 && clock.seconds % 2 ? 0 : 1
                        color: Theme.ink
                        font.family: Theme.mono; font.pixelSize: Theme.sizeClock
                    }
                }
            }
            Column {
                id: date
                anchors.left: clockRow.right
                anchors.leftMargin: 20
                anchors.verticalCenter: clockRow.verticalCenter
                spacing: 2
                Text {
                    text: Qt.formatDate(clock.date, "dddd").toLowerCase()
                    color: Theme.ink
                    font.family: Theme.mono; font.pixelSize: Theme.sizeText
                }
                Text {
                    text: Qt.formatDate(clock.date, "d MMMM").toLowerCase()
                    color: Theme.inkDim
                    font.family: Theme.mono; font.pixelSize: Theme.sizeText
                }
            }
        }

        WatchZone {
            id: watch
            overlay: popLayer
            x: (body.width - width) / 2; y: (body.tb - height) / 2
            width: implicitWidth; height: implicitHeight
            edge: 0; reveal: body.rev(1)
            focused: win.focusZone === this; entered: win.entered === this; dimmed: body.dim(this)
            onClicked: win.step(this); onHovered: win.hover(this)
        }
        PowerZone {
            id: power
            overlay: popLayer
            x: body.width - body.m - width; y: (body.tb - height) / 2
            width: implicitWidth; height: implicitHeight
            edge: 0; reveal: body.rev(2)
            focused: win.focusZone === this; entered: win.entered === this; dimmed: body.dim(this)
            onClicked: win.step(this); onHovered: win.hover(this)
        }

        // ---- right ----------------------------------------------------
        InboxZone {
            id: inbox
            overlay: popLayer
            x: body.width - body.sb + 28; y: body.tb + 36
            width: body.sb - 56; height: implicitHeight
            edge: 1; reveal: body.rev(3)
            focused: win.focusZone === this; entered: win.entered === this; dimmed: body.dim(this)
            onClicked: win.step(this); onHovered: win.hover(this)
        }
        MachineZone {
            id: machine
            overlay: popLayer
            x: inbox.x; y: body.height - body.tb - 36 - height
            width: inbox.width; height: implicitHeight
            edge: 1; reveal: body.rev(4)
            focused: win.focusZone === this; dimmed: win.entered !== null
            onClicked: win.focusZone = this; onHovered: win.hover(this)
        }

        // ---- bottom ---------------------------------------------------
        LinkZone {
            id: link
            overlay: popLayer
            x: body.width - body.m - width; y: body.height - body.tb + (body.tb - height) / 2
            width: implicitWidth; height: implicitHeight
            edge: 2; reveal: body.rev(5)
            focused: win.focusZone === this; entered: win.entered === this; dimmed: body.dim(this)
            onClicked: win.step(this); onHovered: win.hover(this)
        }
        MediaZone {
            id: media
            overlay: popLayer
            visible: Media.present
            x: body.m; y: body.height - body.tb + (body.tb - height) / 2
            width: implicitWidth; height: implicitHeight
            edge: 2; reveal: body.rev(6)
            focused: win.focusZone === this; entered: win.entered === this; dimmed: body.dim(this)
            onClicked: win.step(this); onHovered: win.hover(this)
        }

        // prompts: only the ones that apply right now
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: body.height - body.tb + (body.tb - height) / 2
            spacing: 24
            opacity: body.rev(6)
            Repeater {
                model: win.entered
                    ? win.entered.hints.concat([["esc", "back"]])
                    : [["type", "search"], ["tab", "move"]]
                        .concat(win.focusZone && win.focusZone.enterable ? [["enter", "open " + win.focusZone.title]] : [])
                        .concat([["esc", win.focusZone ? "unfocus" : "close"]])
                Row {
                    required property var modelData
                    spacing: 7
                    Text {
                        text: modelData[0]
                        color: Theme.ink
                        font.family: Theme.mono; font.pixelSize: Theme.sizeLabel; font.weight: Font.Bold
                    }
                    Text {
                        text: modelData[1]
                        color: Theme.inkDim
                        font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
                    }
                }
            }
        }

        // ---- left -----------------------------------------------------
        LevelsZone {
            id: levels
            overlay: popLayer
            x: (body.sb - width) / 2
            y: body.tb + ((drives.visible ? drives.y - body.tb : body.height - 2 * body.tb) - height) / 2
            width: implicitWidth; height: implicitHeight
            edge: 3; reveal: body.rev(7)
            focused: win.focusZone === this; entered: win.entered === this; dimmed: body.dim(this)
            onClicked: win.step(this); onHovered: win.hover(this)
        }
    }

    // removable drives, under the levels; only while something's plugged in
    DrivesZone {
        id: drives
        parent: body
        overlay: popLayer
        visible: Drives.drives.length > 0
        x: 28; y: body.height - body.tb - 36 - height
        width: body.sb - 56; height: implicitHeight
        edge: 3; reveal: body.rev(8)
        focused: win.focusZone === this; entered: win.entered === this; dimmed: body.dim(this)
        onClicked: win.step(this); onHovered: win.hover(this)
    }

    // zones' popups are reparented here, above everything else
    Item {
        id: popLayer
        anchors.fill: parent
        opacity: win.content
        readonly property real bandT: frame.bandT
        readonly property real bandS: frame.bandS
    }

    // a password field in a popup can steal focus; take it back when done
    Connections {
        target: link
        function onAskingChanged() { if (link.asking === null) body.forceActiveFocus(); }
    }
}
