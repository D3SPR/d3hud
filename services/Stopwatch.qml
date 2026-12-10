pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

Singleton {
    id: root

    readonly property string _dir: Quickshell.env("HOME") + "/.local/state/d3hud"

    property bool _running: false
    property real _startedAt: 0
    property real _accumulatedMs: 0
    property real _elapsed: 0

    readonly property bool running: _running
    readonly property real elapsed: _elapsed
    readonly property bool active: running || elapsed > 0

    property int laps: 0
    property real _lapFrom: 0

    function toggle() {
        if (_running)
            pause();
        else
            start();
    }

    function start() {
        if (_running)
            return;
        _running = true;
        _startedAt = Date.now();
        _commit();
    }

    function pause() {
        if (!_running)
            return;
        _accumulatedMs += Date.now() - _startedAt;
        _running = false;
        _startedAt = 0;
        _commit();
    }

    // Announces the time since the last lap in the island.
    function lap() {
        _refresh();
        laps++;
        Shell.show({ kind: "info", icon: Icons.timer, text: "lap " + laps + " · " + format(_elapsed - _lapFrom, true), ms: 4000 });
        _lapFrom = _elapsed;
    }

    function reset() {
        laps = 0;
        _lapFrom = 0;
        _running = false;
        _startedAt = 0;
        _accumulatedMs = 0;
        _commit();
    }

    function format(ms, tenths) {
        const v = Math.max(0, Math.floor(ms));
        const total = Math.floor(v / 1000);
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        const s = total % 60;
        const pad = n => String(n).padStart(2, "0");
        let out = (h > 0 ? h + ":" + pad(m) : pad(m)) + ":" + pad(s);
        if (tenths)
            out += "." + Math.floor((v % 1000) / 100);
        return out;
    }

    function _refresh() {
        _elapsed = Math.max(0, _accumulatedMs + (_running ? Date.now() - _startedAt : 0));
    }

    function _commit() {
        _refresh();
        store.setText(JSON.stringify({
            running: _running,
            startedAt: _startedAt,
            accumulatedMs: _accumulatedMs
        }));
    }

    function _restore(raw) {
        let d;
        try {
            d = JSON.parse(raw);
        } catch (e) {
            return;
        }
        _accumulatedMs = Math.max(0, Number(d.accumulatedMs) || 0);
        _startedAt = Number(d.startedAt) || 0;
        _running = d.running === true && _startedAt > 0;
        _refresh();
    }

    Component.onCompleted: _restore(store.text())

    Process {
        command: ["mkdir", "-p", root._dir]
        running: true
    }

    FileView {
        id: store
        path: root._dir + "/stopwatch.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    Timer {
        interval: 50
        repeat: true
        running: root._running
        onTriggered: root._refresh()
    }
}
