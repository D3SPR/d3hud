pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property real volume: _vol
    readonly property bool muted: _mute
    readonly property real micVolume: _micVol
    readonly property bool micMuted: _micMute

    property real _vol: 0
    property bool _mute: false
    property real _micVol: 0
    property bool _micMute: false

    readonly property real brightness: _max > 0 ? _clamp01(_cur / _max) : 0
    readonly property bool hasBacklight: _max > 0

    signal volumeShown()
    signal micShown()
    signal brightnessShown()

    readonly property var _sink: Pipewire.defaultAudioSink
    readonly property var _source: Pipewire.defaultAudioSource
    readonly property var _sinkAudio: _sink ? _sink.audio : null
    readonly property var _sourceAudio: _source ? _source.audio : null

    // Node audio is only populated while the node is bound.
    PwObjectTracker {
        objects: [root._sink, root._source].filter(o => o)
    }

    // Startup and default-device switches populate values without a user change.
    Timer {
        id: _audioQuiet
        interval: 1000
        onTriggered: {
            root._syncSink(false);
            root._syncSource(false);
        }
    }

    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() { _audioQuiet.restart(); }
        function onDefaultAudioSourceChanged() { _audioQuiet.restart(); }
        function onReadyChanged() { _audioQuiet.restart(); }
    }

    Connections {
        target: root._sinkAudio
        function onVolumesChanged() { root._syncSink(!_audioQuiet.running); }
        function onMutedChanged() { root._syncSink(!_audioQuiet.running); }
    }

    Connections {
        target: root._sourceAudio
        function onVolumesChanged() { root._syncSource(!_audioQuiet.running); }
        function onMutedChanged() { root._syncSource(!_audioQuiet.running); }
    }

    // Read the node directly, store the value, then emit, so handlers see the new value.
    function _syncSink(emit) {
        const a = root._sinkAudio;
        const v = a ? _clamp01(a.volume) : 0, m = a ? a.muted : false;
        const changed = v !== root._vol || m !== root._mute;
        root._vol = v;
        root._mute = m;
        if (emit && changed)
            root.volumeShown();
    }

    function _syncSource(emit) {
        const a = root._sourceAudio;
        const v = a ? _clamp01(a.volume) : 0, m = a ? a.muted : false;
        const changed = v !== root._micVol || m !== root._micMute;
        root._micVol = v;
        root._micMute = m;
        if (emit && changed)
            root.micShown();
    }

    function _clamp01(x) {
        return Math.max(0, Math.min(1, x));
    }

    function setVolume(v) {
        if (_sinkAudio)
            _sinkAudio.volume = _clamp01(v);
    }

    function toggleMute() {
        if (_sinkAudio)
            _sinkAudio.muted = !_sinkAudio.muted;
    }

    function setMic(v) {
        if (_sourceAudio)
            _sourceAudio.volume = _clamp01(v);
    }

    function toggleMicMute() {
        if (_sourceAudio)
            _sourceAudio.muted = !_sourceAudio.muted;
    }

    // Backlight

    property string _backlight: ""
    readonly property string _dir: _backlight ? "/sys/class/backlight/" + _backlight : ""
    property real _max: 0
    property real _cur: 0
    property bool _haveCur: false

    function _setCur(v) {
        if (Number.isNaN(v))
            return;
        const first = !_haveCur;
        const changed = v !== _cur;
        _cur = v;
        _haveCur = true;
        if (changed && !first)
            root.brightnessShown();
    }

    Process {
        id: _lsBacklight
        command: ["sh", "-c", "ls /sys/class/backlight 2>/dev/null | grep -v appletb | head -n 1"]
        stdout: StdioCollector {
            id: _lsOut
            onStreamFinished: root._backlight = _lsOut.text.trim()
        }
    }

    FileView {
        path: root._dir ? root._dir + "/max_brightness" : ""
        onLoaded: root._max = parseFloat(text()) || 0
    }

    FileView {
        id: _brightFile
        path: root._dir ? root._dir + "/brightness" : ""
        watchChanges: true
        onLoaded: root._setCur(parseFloat(text()))
        onFileChanged: reload()
    }

    property int _pendingPct: -1

    Process {
        id: _setBright
        onExited: {
            if (root._pendingPct >= 0)
                root._runBrightness();
        }
    }

    function _runBrightness() {
        const pct = _pendingPct;
        _pendingPct = -1;
        _setBright.command = ["brightnessctl", "-q", "-d", root._backlight, "set", pct + "%"];
        _setBright.running = true;
    }

    function setBrightness(v) {
        if (!hasBacklight)
            return;
        // Keep at least 1% so a slider cannot blank the panel.
        _pendingPct = Math.round(Math.max(0.01, _clamp01(v)) * 100);
        if (!_setBright.running)
            _runBrightness();
    }

    Component.onCompleted: {
        _audioQuiet.restart();
        _lsBacklight.running = true;
    }
}
