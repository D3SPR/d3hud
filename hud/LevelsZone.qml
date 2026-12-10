import QtQuick
import qs.config
import qs.components
import qs.services

// Volume, mic and brightness down the left side: each a value, its name and a
// line bar. Entered: up/down pick one, left/right set it, enter mutes.
Zone {
    id: root

    tag: "3"
    title: "levels"
    hints: [["↑ ↓", "pick"], ["← →", "adjust"], ["enter", "mute"]]
    implicitWidth: col.implicitWidth
    implicitHeight: col.implicitHeight

    property int pick: 0
    readonly property var faders: [
        { name: "volume", value: Osd.volume, off: Osd.muted, set: v => Osd.setVolume(v), mute: () => Osd.toggleMute() },
        { name: "mic", value: Osd.micVolume, off: Osd.micMuted, set: v => Osd.setMic(v), mute: () => Osd.toggleMicMute() },
        { name: "brightness", value: Osd.brightness, off: false, set: v => Osd.setBrightness(Math.max(0.01, v)), mute: null }
    ]

    function key(e) {
        const f = faders[pick];
        if (e.key === Qt.Key_Up) { pick = (pick + 2) % 3; return true; }
        if (e.key === Qt.Key_Down) { pick = (pick + 1) % 3; return true; }
        if (e.key === Qt.Key_Right) { f.set(Math.min(1, f.value + 0.05)); return true; }
        if (e.key === Qt.Key_Left) { f.set(Math.max(0, f.value - 0.05)); return true; }
        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && f.mute) { f.mute(); return true; }
        return false;
    }

    Column {
        id: col
        spacing: 30

        Repeater {
            model: root.faders
            Item {
                id: fader
                required property var modelData
                required property int index
                readonly property bool sel: root.entered && root.pick === index
                width: 100
                height: bar.y + bar.height

                Readout {
                    id: out
                    width: parent.width
                    value: fader.modelData.off ? "off" : Math.round(fader.modelData.value * 100)
                    valueColor: fader.modelData.off ? Theme.inkDim : Theme.ink
                    label: fader.modelData.name
                    labelColor: fader.sel ? Theme.accent : Theme.inkDim
                }
                Bar {
                    id: bar
                    anchors.top: out.bottom; anchors.topMargin: 10
                    width: parent.width
                    value: fader.modelData.value
                    off: fader.modelData.off
                }

                // wheel nudges, right-click mutes, and a press or drag on the
                // bar sets the level where the pointer is
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    property bool dragging: false
                    function setAt(x) {
                        const p = mapToItem(bar, x, 0);
                        fader.modelData.set(Math.max(0, Math.min(1, p.x / bar.width)));
                    }
                    onWheel: e => fader.modelData.set(Math.max(0, Math.min(1, fader.modelData.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))))
                    onPressed: e => {
                        root.pick = fader.index;
                        if (e.button === Qt.RightButton) { if (fader.modelData.mute) fader.modelData.mute(); return; }
                        dragging = mapToItem(bar, e.x, e.y).y >= -12;
                        if (dragging) setAt(e.x);
                    }
                    onReleased: dragging = false
                    onPositionChanged: e => {
                        if (dragging) setAt(e.x);
                        else root.hovered();
                    }
                }
            }
        }
    }
}
