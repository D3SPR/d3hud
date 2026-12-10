pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The keyboard backlight, 0 to 1. Loaded only where something uses it.
Singleton {
    id: root

    readonly property real level: _max > 0 ? Math.max(0, Math.min(1, _cur / _max)) : 0

    readonly property string _dir: "/sys/class/leds/:white:kbd_backlight"
    property real _max: 0
    property real _cur: 0
    property int _pending: -1

    function set(v) {
        _pending = Math.round(Math.max(0, Math.min(1, v)) * 100);
        if (!setter.running) _run();
    }
    function _run() {
        const pct = _pending;
        _pending = -1;
        setter.command = ["brightnessctl", "-q", "-d", "*kbd_backlight", "set", pct + "%"];
        setter.running = true;
    }

    FileView {
        path: root._dir + "/max_brightness"
        printErrors: false
        onLoaded: root._max = parseFloat(text()) || 0
    }
    FileView {
        path: root._dir + "/brightness"
        printErrors: false
        watchChanges: true
        onLoaded: root._cur = parseFloat(text()) || 0
        onFileChanged: reload()
    }
    Process {
        id: setter
        onExited: if (root._pending >= 0) root._run()
    }
}
