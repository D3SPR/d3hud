pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool recording: recProc.running
    readonly property real startedAt: _startedAt
    readonly property string lastFile: _lastFile

    property real _startedAt: 0
    property string _lastFile: ""
    property string _pendingFile: ""
    property string _dir: ""
    property string _mode: ""
    property bool _busy: false
    property bool _stopping: false

    function startScreen() {
        _begin("screen");
    }

    function startRegion() {
        _begin("region");
    }

    function stop() {
        if (!recording || _stopping)
            return;
        _stopping = true;
        recProc.signal(2);
    }

    function toggle() {
        if (recording)
            stop();
        else
            startScreen();
    }

    function _begin(mode) {
        if (recording || _busy)
            return;
        _busy = true;
        _mode = mode;
        prepProc.running = true;
    }

    function _nextFile() {
        const d = new Date();
        const p = n => String(n).padStart(2, "0");
        const stamp = d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate())
            + "_" + p(d.getHours()) + "-" + p(d.getMinutes()) + "-" + p(d.getSeconds());
        return _dir + "/Recording_" + stamp + ".mp4";
    }

    function _spawn(args) {
        _pendingFile = _nextFile();
        _startedAt = Date.now();
        _busy = false;
        _stopping = false;
        recProc.command = args.concat(["-o", _pendingFile]);
        recProc.running = true;
    }

    function _fail(msg) {
        _busy = false;
        Quickshell.execDetached(["notify-send", "-a", "D3HUD", "Recording failed", msg]);
    }

    Process {
        id: prepProc
        command: ["sh", "-c", 'd="$HOME/videos"; [ -d "$d" ] || d="$HOME/Videos"; d="$d/Recordings"; mkdir -p "$d" && printf %s "$d"']
        stdout: StdioCollector { id: prepOut }
        onExited: (code) => {
            const dir = prepOut.text.trim();
            if (code !== 0 || !dir) {
                root._fail("Could not create the recordings folder");
                return;
            }
            root._dir = dir;
            if (root._mode === "region")
                slurpProc.running = true;
            else
                niriProc.running = true;
        }
    }

    Process {
        id: niriProc
        command: ["niri", "msg", "--json", "focused-output"]
        stdout: StdioCollector { id: niriOut }
        onExited: (code) => {
            let name = "";
            try {
                name = JSON.parse(niriOut.text).name || "";
            } catch (e) {}
            if (code !== 0 || !name) {
                root._fail("Could not find the focused output");
                return;
            }
            root._spawn(["gpu-screen-recorder", "-w", name, "-f", "60", "-a", "default_output"]);
        }
    }

    Process {
        id: slurpProc
        command: ["slurp", "-f", "%wx%h+%x+%y"]
        stdout: StdioCollector { id: slurpOut }
        onExited: (code) => {
            const geo = slurpOut.text.trim();
            if (code !== 0 || !geo) {
                root._busy = false;
                return;
            }
            root._spawn(["gpu-screen-recorder", "-w", "region", "-region", geo, "-f", "60", "-a", "default_output"]);
        }
    }

    Process {
        id: recProc
        stderr: StdioCollector { id: recErr }
        onExited: (code) => {
            const requested = root._stopping;
            root._stopping = false;
            if (code !== 0 && !requested) {
                const why = recErr.text.trim() || ("gpu-screen-recorder exited with code " + code);
                Quickshell.execDetached(["notify-send", "-a", "D3HUD", "Recording failed", why]);
                return;
            }
            root._lastFile = root._pendingFile;
            Quickshell.execDetached(["notify-send", "-a", "D3HUD", "Recording saved", root._pendingFile]);
        }
    }
}
