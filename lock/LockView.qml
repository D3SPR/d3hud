import QtQuick
import QtQuick.Effects
import qs.config
import qs.services

// One screen of the lock, over the wallpaper. Two layouts:
//   rest     the date over a huge clock in the middle (nights, until you type)
//   spread   clock top left, date top right (all day, and at night while
//            typing): Lock.spread. The greeting types in, centred, once
//            you type.
// A `>` waits bottom left and the alerts bottom right in both; at rest the
// tidepool sits between them.
//
// Lengths are in u, a thousandth of the screen height. m runs 0 (rest) →
// 1 (spread); every position is an interpolation on it.
Item {
    id: view

    property string mode: "lock"     // lock | in (fade over the desktop) | out (fade off it)
    property bool primary: true      // other screens keep the date and clock only
    property string wallpaper: ""

    readonly property real u: height / 1000
    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real margin: 64 * u
    readonly property var pop: [0.34, 1.28, 0.64, 1, 1, 1]

    function lerp(a, b, t) { return a + (b - a) * t; }

    // in: everything fades up over the desktop, the text rising into place
    property real rise: mode === "in" ? 1 : 0
    Component.onCompleted: {
        if (mode === "in") riseIn.start();
        if (wallpaper) over.source = "file://" + wallpaper;
        built = true;
    }

    property bool built: false
    onWallpaperChanged: {
        const url = "file://" + wallpaper;
        if (!built || !wallpaper || url === over.source.toString()) return;
        fade.stop();
        under.source = over.source;
        over.opacity = 0;
        over.source = url;
        if (over.status === Image.Ready) fade.restart();
    }
    // out: tell Lock once this cover has a frame on screen
    Connections {
        target: view.mode === "out" && view.primary ? view.Window.window : null
        function onFrameSwapped() { Lock.coverDrawn(); }
    }

    NumberAnimation {
        id: riseIn
        target: view; property: "rise"; to: 0; duration: 650
        easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1]
    }

    // other screens follow the schedule but not your typing
    readonly property bool spread: Lock.spread && (primary || !Lock.night)
    property real m: spread ? 1 : 0
    Behavior on m { NumberAnimation { duration: 600; easing.type: Easing.BezierSpline; easing.bezierCurve: view.pop } }

    // unlocked: the text goes first, then the wallpaper
    property real gone: Lock.folding ? 1 : 0
    Behavior on gone { NumberAnimation { duration: 240; easing.type: Easing.InCubic } }
    property real out: Lock.folding ? 1 : 0
    Behavior on out {
        SequentialAnimation {
            PauseAnimation { duration: 260 }
            NumberAnimation { duration: 480; easing.type: Easing.InOutQuad }
        }
    }

    // darker while typing, so the text holds up on any wallpaper; nearly
    // black at night
    property real dim: Lock.night ? 0.96 : spread ? 0.34 : 0.1
    Behavior on dim { NumberAnimation { duration: 500 } }

    Item {
        id: backdrop
        anchors.fill: parent
        opacity: (1 - view.rise) * (1 - view.out)

        // the wallpaper; a new one (the rotation, while locked) fades in over
        // the old one
        Image {
            id: under
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(view.width, view.height)
        }
        Image {
            id: over
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(view.width, view.height)
            onStatusChanged: if (status === Image.Ready && opacity < 1) fade.restart()
        }
        NumberAnimation {
            id: fade
            target: over; property: "opacity"; to: 1; duration: 1000
            easing.type: Easing.InOutQuad
            onFinished: under.source = ""
        }
        Rectangle {
            anchors.fill: parent
            color: Theme.frame
            opacity: view.dim
        }
    }

    Item {
        id: content
        width: view.width
        height: view.height
        y: (view.rise * 40 - view.gone * 16) * view.u
        opacity: (1 - view.rise) * (1 - view.gone)

        // a soft shadow under all the text
        layer.enabled: true
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55)
            shadowBlur: 0.6
            blurMax: 32
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 2 * view.u
        }

        // clock: huge in the middle (as wide as the screen allows) → small in
        // the top left
        Item {
            id: clock
            readonly property real size: 600 * view.u
            readonly property real ink: digits.tightBoundingRect.height
            readonly property real big: 0.95 * Math.min(1, (view.width - 2 * view.margin) / clockText.implicitWidth)
            readonly property real small: 0.225
            readonly property real s: view.lerp(big, small, view.m)
            x: view.lerp(view.cx, view.margin + clockText.implicitWidth * small / 2, view.m)
            y: view.lerp(view.cy + 40 * view.u, view.margin + ink * small / 2, view.m)
            transform: Scale { xScale: clock.s; yScale: clock.s }

            Text {
                id: clockText
                x: -implicitWidth / 2
                // centre the digits' ink, not the line box
                y: -(baselineOffset + digits.tightBoundingRect.y + digits.tightBoundingRect.height / 2)
                text: Lock.time
                color: Theme.ink
                renderType: Text.CurveRendering
                font.family: Theme.mono
                font.weight: Font.ExtraBold
                font.pixelSize: Math.round(clock.size)
                font.letterSpacing: -8 * view.u
            }
            TextMetrics {
                id: digits
                font: clockText.font
                text: "0123456789"
            }
        }

        // date: written out, centred over the clock at rest; dd/MM/yy and
        // bold like the clock in the top right, as wide as the corner clock
        // and its digits level with it. The two cross-fade as they move.
        readonly property real dateRestY: view.cy + 40 * view.u - clock.ink * clock.big / 2 - 70 * view.u
        readonly property real dateCornerY: view.margin + clock.ink * clock.small / 2
        readonly property real fadeM: Math.min(Math.max(view.m, 0), 1)

        Text {
            readonly property real big: 39.6 * view.u
            x: view.lerp(view.cx - implicitWidth / 2, view.width - view.margin - implicitWidth, view.m)
            y: view.lerp(content.dateRestY, content.dateCornerY, view.m) - implicitHeight / 2
            opacity: 1 - content.fadeM
            visible: opacity > 0
            text: Lock.date
            color: Theme.ink
            font.family: Theme.mono
            font.pixelSize: Math.round(big)
            font.weight: Font.DemiBold
            font.letterSpacing: big * 0.16
        }

        Text {
            id: shortDate
            readonly property real big: clockText.implicitWidth * clock.small / dateRef.advanceWidth * 100
            x: view.lerp(view.cx - implicitWidth / 2, view.width - view.margin - implicitWidth, view.m)
            // centre the digits' ink, like the clock
            y: view.lerp(content.dateRestY, content.dateCornerY, view.m)
                - (baselineOffset + dateInk.tightBoundingRect.y + dateInk.tightBoundingRect.height / 2)
            opacity: content.fadeM
            visible: opacity > 0
            text: Qt.formatDate(Lock.now, "dd/MM/yy")
            color: Theme.ink
            font.family: Theme.mono
            font.pixelSize: Math.round(big)
            font.weight: Font.ExtraBold
            TextMetrics {
                id: dateRef
                font.family: Theme.mono
                font.weight: Font.ExtraBold
                font.pixelSize: 100
                text: "00/00/00"
            }
            TextMetrics {
                id: dateInk
                font: shortDate.font
                text: "0123456789"
            }
        }

        // greeting, centred, typed in once you type
        TypeLine {
            anchors.centerIn: parent
            visible: view.primary && Lock.active
            full: Lock.greeting
            delay: 300
            size: 84 * view.u
            weight: Font.Medium
            color: Theme.ink
        }

        // alerts, bottom right
        Column {
            visible: view.primary
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 72 * view.u
            anchors.bottomMargin: 65 * view.u
            spacing: 10 * view.u

            Repeater {
                model: Alerts.items
                PromptTag {
                    required property var modelData
                    anchors.right: parent.right
                    anchors.verticalCenter: undefined
                    text: modelData.text
                    fill: modelData.level === "danger" ? Theme.danger : modelData.level === "warn" ? Theme.warn : Theme.ink
                    ink: modelData.level === "danger" ? "#3b0905" : modelData.level === "warn" ? "#3a2400" : Theme.frame
                    size: 22 * view.u
                }
            }
        }

        // prompt, bottom left
        Item {
            id: prompt
            visible: view.primary
            readonly property real big: 35.2 * view.u
            x: 72 * view.u
            y: view.height - 65 * view.u - height
            width: row.implicitWidth
            height: big * 1.45

            property real shake: 0
            SequentialAnimation {
                id: shaker
                readonly property real s: 16 * view.u
                NumberAnimation { target: prompt; property: "shake"; to: -1.1 * shaker.s; duration: 84 }
                NumberAnimation { target: prompt; property: "shake"; to: 0.9 * shaker.s; duration: 84 }
                NumberAnimation { target: prompt; property: "shake"; to: -0.6 * shaker.s; duration: 84 }
                NumberAnimation { target: prompt; property: "shake"; to: 0.3 * shaker.s; duration: 84 }
                NumberAnimation { target: prompt; property: "shake"; to: 0; duration: 84 }
            }

            property int dropping: 0
            Connections {
                target: Lock
                function onWrong() {
                    prompt.dropping = 0;
                    prompt.dropping = Lock.submitted;
                    shaker.restart();
                    dropped.interval = 800 + Lock.submitted * 35;
                    dropped.restart();
                }
            }
            Timer {
                id: dropped
                onTriggered: prompt.dropping = 0
            }

            Row {
                id: row
                x: prompt.shake
                height: parent.height
                spacing: prompt.big * 0.6

                PromptTag {
                    visible: Lock.wrongs > 0
                    text: Lock.wrongs > 1 ? "Wrong ×" + Lock.wrongs : "Wrong"
                    fill: Theme.danger
                    ink: "#3b0905"
                    size: prompt.big * 0.85
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ">"
                    color: Theme.ink
                    font.family: Theme.mono
                    font.pixelSize: Math.round(prompt.big)
                    font.weight: Font.Bold
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter

                    Item {
                        width: Math.max(blocks.implicitWidth, drops.implicitWidth)
                        height: blocks.implicitHeight
                        Text {
                            id: blocks
                            text: "▮".repeat(Lock.state === "ok" ? Lock.submitted : Lock.typed.length)
                            color: Theme.ink
                            font.family: Theme.mono
                            font.pixelSize: Math.round(prompt.big)
                            font.letterSpacing: prompt.big * 0.1
                        }
                        Row {
                            id: drops
                            Repeater {
                                model: prompt.dropping
                                Text {
                                    id: drop
                                    required property int index
                                    text: "▮"
                                    color: Theme.ink
                                    font.family: Theme.mono
                                    font.pixelSize: Math.round(prompt.big)
                                    font.letterSpacing: prompt.big * 0.1
                                    SequentialAnimation {
                                        running: true
                                        PauseAnimation { duration: 200 + drop.index * 35 }
                                        ParallelAnimation {
                                            NumberAnimation { target: drop; property: "y"; to: prompt.big * 0.82; duration: 550; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.9, 0.5, 1, 1] }
                                            NumberAnimation { target: drop; property: "opacity"; to: 0; duration: 550 }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // block cursor, only while typing
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Lock.active && Lock.state !== "ok" && view.primary
                        width: prompt.big * 0.6
                        height: prompt.big * 1.15
                        color: Theme.ink
                        SequentialAnimation on opacity {
                            running: Lock.active && !Lock.checking
                            loops: Animation.Infinite
                            PropertyAction { value: 0.8 }
                            PauseAnimation { duration: 530 }
                            PropertyAction { value: 0 }
                            PauseAnimation { duration: 530 }
                        }
                    }

                    Text {
                        visible: Lock.state === "ok"
                        text: " OK"
                        color: Theme.good
                        font.family: Theme.mono
                        font.pixelSize: Math.round(prompt.big)
                    }
                }

                PromptTag {
                    visible: Lock.caps
                    text: "Caps"
                    fill: Theme.warn
                    ink: "#3a2400"
                    size: prompt.big * 0.85
                }
            }
        }
    }

    // the tidepool (services/Tidepool): the night layout only, along the
    // bottom between the prompt and the alerts, sinking away when you type.
    // Outside content, with its own shadow layer.
    Item {
        id: pond
        visible: view.primary && Lock.night && opacity > 0
        readonly property real fit: (view.width - 600 * view.u) / (Tidepool.cols * cellRef.advanceWidth / 100)
        readonly property real size: Math.round(Math.min(20 * view.u, fit))
        readonly property real cw: cell.advanceWidth
        readonly property real ch: Math.round(size * 1.2)
        // ligatures off
        readonly property var plain: ({ "calt": 0, "liga": 0 })
        width: Tidepool.cols * cw
        height: Tidepool.rows * ch
        x: Math.round((view.width - width) / 2)
        y: view.height - 65 * view.u - height + (view.rise * 40 - view.gone * 16 + content.fadeM * 14) * view.u
        opacity: (1 - view.rise) * (1 - view.gone) * (1 - content.fadeM)

        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55)
            shadowBlur: 0.6
            blurMax: 32
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 2 * view.u
        }

        TextMetrics {
            id: cellRef
            font.family: Theme.mono
            font.pixelSize: 100
            text: "~"
        }
        TextMetrics {
            id: cell
            font.family: Theme.mono
            font.pixelSize: pond.size
            text: "~"
        }

        Repeater {
            model: [Theme.inkFaint, Theme.inkDim, Theme.ink]
            Text {
                required property color modelData
                required property int index
                text: Tidepool.layers[index]
                color: modelData
                textFormat: Text.PlainText
                font.family: Theme.mono
                font.pixelSize: pond.size
                font.features: pond.plain
                lineHeightMode: Text.FixedHeight
                lineHeight: pond.ch
            }
        }

        // K41R0, glowing in the accent
        Text {
            x: Tidepool.jellyX * pond.cw
            y: Tidepool.jellyY * pond.ch
            text: Tidepool.jelly
            color: Theme.accent
            textFormat: Text.PlainText
            font.family: Theme.mono
            font.pixelSize: pond.size
            font.features: pond.plain
            lineHeightMode: Text.FixedHeight
            lineHeight: pond.ch
            layer.enabled: pond.visible
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Theme.accent
                shadowOpacity: 0.7
                shadowBlur: 1
                blurMax: 16
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
            }
        }
    }

    // a line that types itself in when a greeting is picked. Sized to the whole
    // line up front, so a centred line doesn't drift as it grows.
    component TypeLine: Text {
        id: tl
        property string full
        property int delay
        property real size
        property int weight: Font.Normal
        property real shown: Lock.spread ? full.length : 0
        width: whole.advanceWidth
        text: full.slice(0, Math.round(shown))
        font.family: Theme.mono
        font.pixelSize: Math.round(size)
        font.weight: weight
        TextMetrics {
            id: whole
            font: tl.font
            text: tl.full
        }
        Connections {
            target: Lock
            function onGreetingPicked() {
                typing.stop();
                tl.shown = 0;
                typing.start();
            }
        }
        SequentialAnimation {
            id: typing
            PauseAnimation { duration: tl.delay }
            NumberAnimation { target: tl; property: "shown"; from: 0; to: tl.full.length; duration: tl.full.length * 22 }
        }
    }

    component PromptTag: Rectangle {
        id: tag
        property alias text: label.text
        property color fill
        property color ink
        property real size
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: label.implicitWidth + size
        height: size * 1.5
        color: fill
        Text {
            id: label
            anchors.centerIn: parent
            color: tag.ink
            font.family: Theme.mono
            font.pixelSize: Math.round(tag.size)
            font.weight: Font.Bold
        }
    }
}
