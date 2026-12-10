import QtQuick
import qs.config
import qs.services
import qs.components

// Bottom left, only while something is loaded: a block equaliser that moves
// while it plays, the track over its artist, and a line bar for progress.
// Entered: enter or space plays/pauses, left/right skip.
Zone {
    id: root

    tag: "6"
    title: "media"
    hints: [["enter", p && p.isPlaying ? "pause" : "play"], ["← →", "previous / next"]]
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    readonly property var p: Media.player
    readonly property real len: p ? (p.length > 1e5 ? p.length / 1e6 : p.length) : 0
    property real pos: 0
    Timer {
        interval: 500; repeat: true; triggeredOnStart: true; running: root.visible && root.p !== null
        onTriggered: root.pos = root.p ? (root.p.position > 1e5 ? root.p.position / 1e6 : root.p.position) : 0
    }
    function mouse(b) {
        if (!p) return true;
        if (b === Qt.LeftButton) p.togglePlaying();
        else if (b === Qt.RightButton) p.next();
        else p.previous();
        return true;
    }

    function key(e) {
        if (!p) return false;
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { p.togglePlaying(); return true; }
        if (e.key === Qt.Key_Left) { p.previous(); return true; }
        if (e.key === Qt.Key_Right) { p.next(); return true; }
        return false;
    }

    // equaliser frames, stepped like a TUI redraw
    property int frame: 0
    Timer { interval: 160; repeat: true; running: root.visible && root.p && root.p.isPlaying; onTriggered: root.frame++ }
    readonly property var eq: ["▂▅▃", "▅▃▆", "▃▆▂", "▆▂▅", "▄▇▃", "▂▄▆"]

    Row {
        id: row
        spacing: 14
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.p && root.p.isPlaying ? root.eq[root.frame % root.eq.length] : "❚❚ "
            color: Theme.accent
            font.family: Theme.mono; font.pixelSize: Theme.sizeText
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(300, Math.max(160, trackText.implicitWidth, artistText.implicitWidth))
            spacing: 2
            Text {
                id: trackText
                width: parent.width; elide: Text.ElideRight
                text: root.p ? root.p.trackTitle : ""
                color: Theme.ink
                font.family: Theme.mono; font.pixelSize: Theme.sizeText
            }
            Text {
                id: artistText
                width: parent.width; elide: Text.ElideRight
                text: root.p ? (root.p.trackArtist || root.p.identity) : ""
                color: Theme.inkDim
                font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
            }
            Item { width: 1; height: 6; visible: root.len > 0 }
            Bar {
                visible: root.len > 0
                width: parent.width
                value: root.pos / Math.max(1, root.len)
                fill: Theme.inkDim
            }
        }
    }
}
