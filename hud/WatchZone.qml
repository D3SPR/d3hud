import QtQuick
import qs.config
import qs.components
import qs.services

// The stopwatch, top centre: the time over a "stopwatch" label, its dot
// blinking while it counts. Out of the way until it's running or you move
// onto it. A screen recording shows here too, with a red "recording" dot.
Zone {
    id: root

    tag: "1"
    title: "stopwatch"
    hints: [["enter", Stopwatch.running ? "pause" : "start"], ["⌫", "reset"]]
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    function mouse(b) {
        if (b === Qt.RightButton) Stopwatch.reset();
        else if (b === Qt.LeftButton) Stopwatch.toggle();
        return true;
    }

    function key(e) {
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { Stopwatch.toggle(); return true; }
        if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) { Stopwatch.reset(); return true; }
        return false;
    }

    property real now: Date.now()
    Timer { interval: 500; repeat: true; running: Recorder.recording; onTriggered: root.now = Date.now() }

    Row {
        id: row
        spacing: 40

        Readout {
            visible: Recorder.recording
            value: Stopwatch.format(Math.max(0, root.now - Recorder.startedAt), false)
            label: "recording"
            dot: Theme.danger
            blink: Recorder.recording
        }
        Readout {
            opacity: Stopwatch.active || root.focused || root.entered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.base } }
            value: Stopwatch.format(Stopwatch.elapsed, true)
            valueColor: Stopwatch.active ? Theme.ink : Theme.inkFaint
            label: Stopwatch.running || !Stopwatch.active ? "stopwatch" : "paused"
            dot: Stopwatch.running ? Theme.accent : "transparent"
            blink: Stopwatch.running
        }
    }
}
