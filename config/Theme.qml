pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Colours, type sizes and timings. The neutrals (frame, ink) are fixed; the
// accent and error colours come from ~/.cache/d3hud/colors.json, which matugen
// renders from the wallpaper, and reload when it changes. With
// followWallpaper off the accent is plain ink.
Singleton {
    id: root

    property var _c: ({})
    function _pick(key, fallback) {
        return _c[key] !== undefined ? _c[key] : fallback;
    }

    readonly property bool followWallpaper: true

    readonly property color accent: followWallpaper ? _pick("primary", ink) : ink
    readonly property color accentInk: followWallpaper ? _pick("onPrimary", inkBg) : inkBg
    readonly property color danger: followWallpaper ? _pick("error", "#ff5a52") : "#ff5a52"
    readonly property color good: "#b8f2a0"
    readonly property color warn: "#ffc76b"

    readonly property string mono: "JetBrains Mono"
    readonly property string iconFont: "Phosphor"

    // four sizes: small labels, text, a zone's value, the clock
    readonly property int sizeLabel: 15
    readonly property int sizeText: 16
    readonly property int sizeValue: 26
    readonly property int sizeClock: 64

    // the frame's fill, its grey ink, and the track behind bars
    readonly property color frame: "#0b0c0b"
    readonly property color ink: "#d5d8d2"
    readonly property color inkDim: "#80857c"
    readonly property color inkFaint: "#4a4e47"
    readonly property color inkBg: "#0b0c0b"
    readonly property color hair: "#2a2d28"
    // matches `geometry-corner-radius` in niri's config.kdl
    readonly property int windowRadius: 20

    readonly property int fast: 160
    readonly property int base: 300
    readonly property int slow: 460

    FileView {
        path: Quickshell.env("HOME") + "/.cache/d3hud/colors.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root._c = JSON.parse(text());
            } catch (e) {
                console.warn("d3hud: bad colors.json:", e);
            }
        }
    }
}
