pragma Singleton
import QtQuick
import Quickshell

// The night lock's pond: a ripple height field drawn as text, with the fleet
// living in it (port of ~/.local/share/kairo/tidepool.py). One sim shared by
// every lock surface. Runs at 10 fps, only while the big clock is up at
// night; Alerts.fleet says who's awake.
//
// The water grid is twice as tall as the text (rows * 2 + 1) and drawn by
// slope. Output is one string per colour (rows joined by \n, spaces where
// another colour draws) plus the jellyfish, drawn on its own so it can glow.
Singleton {
    id: root

    readonly property int cols: 108
    readonly property int rows: 6
    readonly property bool running: Lock.busy && Lock.night && !Lock.spread

    // faint, dim, ink
    property var layers: ["", "", ""]
    property int jellyX: 0
    property int jellyY: 0
    property string jelly: ""

    readonly property real damp: 0.98
    readonly property real drops: 0.4      // raindrops a second
    readonly property real amb: 0.8        // ambient shimmer
    readonly property var rampT: [0.22, 0.42, 0.7, 1.05, 1.6]
    readonly property var rampCh: [" ", ".", "-", "~", "≈", "*"]
    readonly property var rampCol: [0, 1, 1, 1, 2, 3]

    property var _cur: null
    property var _nxt: null
    property var _cr: []
    property real _t: 0
    property real _acc: 0
    property real _last: 0

    onRunningChanged: {
        if (!running) return;
        if (!_cur) _init();
        _last = Date.now();
        _render();
    }

    Timer {
        interval: 100
        repeat: true
        running: root.running
        onTriggered: root._tick()
    }

    Connections {
        target: Alerts
        function onFleetChanged() { if (root._cur) root._applyFleet(); }
    }

    function _rnd(a, b) { return a + Math.random() * (b - a); }

    function _init() {
        const n = cols * (rows * 2 + 1);
        _cur = new Float32Array(n);
        _nxt = new Float32Array(n);
        _cr = [
            { name: "caspian", right: ["}(o_o){"], left: ["}(o_o){"], speed: 4, pause: [1, 3.5] },
            { name: "mackenzie", right: ["_@_'"], left: ["'_@_"], hidden: ["@"], speed: 0.55, pause: [2, 6] },
            { name: "theodore", right: ["[#]}"], left: ["{[#]"], hidden: ["[#]"], speed: 1.1, pause: [3, 8], corner: true },
            { name: "mobius", right: ["><>"], left: ["<><"], speed: 12, pause: [0.2, 1.8] },
            { name: "kairo", jelly: true, speed: 1.3, pause: [1, 4] },
        ].map(c => Object.assign({ x: 0, y: 0, tx: 0, ty: 0, face: 1, wait: 0, hide: 0, awake: true }, c));
        for (const c of _cr) {
            if (c.corner) {
                c.face = -1;
                _toCorner(c);
            } else {
                _pick(c);
                c.x = c.tx;
                c.y = c.ty;
                c.wait = _rnd(0, 2);
            }
        }
        _applyFleet();
        for (let k = 0; k < 40; k++) _step(1 / 30);
    }

    function _applyFleet() {
        const f = Alerts.fleet;
        for (const c of _cr) {
            if (c.jelly) continue;
            const was = c.awake;
            c.awake = !f || f[c.name] === true;
            if (c.awake === was) continue;
            c.wait = 0;
            if (c.awake) _pick(c);
            else if (c.corner) _toCorner(c);
        }
    }

    function _sprite(c) {
        if (c.jelly) return ["(~)", Math.floor(_t * 2.2) % 2 ? "/|\\" : "\\|/"];
        if ((c.hide > 0 || !c.awake) && c.hidden) return c.hidden;
        return c.face > 0 ? c.right : c.left;
    }

    function _width(s) { return Math.max(...s.map(l => l.length)); }

    // a random spot where the whole sprite fits
    function _pick(c) {
        const s = c.jelly ? ["(~)", "/|\\"] : c.right;
        const w = _width(s), h = s.length;
        c.tx = _rnd(w / 2, cols - w / 2);
        c.ty = _rnd((h - 1) / 2, rows - 1 - (h - 1) / 2);
    }

    function _toCorner(c) {
        c.x = c.tx = cols - _width(c.left) / 2;
        c.y = c.ty = rows - 1;
    }

    function _disturb(x, y, s) {
        const X = Math.round(x), Y = Math.round(y * 2 + 1);
        if (X > 0 && X < cols - 1 && Y > 0 && Y < rows * 2) _cur[Y * cols + X] += s;
    }

    // a raindrop; the shy ones pull in if it lands close
    function _drop(x, y, s) {
        _disturb(x, y, s);
        for (const c of _cr)
            if (c.hidden && c.awake && Math.hypot(c.x - x, (c.y - y) * 2) < 8) c.hide = 3 + Math.random();
    }

    function _tick() {
        const now = Date.now();
        _acc += Math.min(0.2, (now - _last) / 1000);
        _last = now;
        while (_acc >= 1 / 30) {
            _step(1 / 30);
            _acc -= 1 / 30;
        }
        _render();
    }

    function _step(dt) {
        _t += dt;
        const W = cols, SH = rows * 2 + 1, cur = _cur, nxt = _nxt;
        for (let y = 1; y < SH - 1; y++) {
            for (let x = 1; x < W - 1; x++) {
                const i = y * W + x;
                nxt[i] = ((cur[i - 1] + cur[i + 1] + cur[i - W] + cur[i + W]) * 0.5 - nxt[i]) * damp;
            }
        }
        _cur = nxt;
        _nxt = cur;

        if (Math.random() < dt * drops) _drop(_rnd(2, W - 2), _rnd(0, rows - 1), _rnd(25, 60));

        for (const c of _cr) {
            c.hide = Math.max(0, c.hide - dt);
            if (!c.awake || c.hide > 0) continue;
            if (c.wait > 0) {
                c.wait -= dt;
                if (c.wait <= 0) _pick(c);
                continue;
            }
            const dx = c.tx - c.x, dy = (c.ty - c.y) * 2, d = Math.hypot(dx, dy);
            const sp = c.speed * (c.jelly ? 0.6 + 0.4 * Math.sin(_t * 1.7) : 1);
            const st = sp * dt;
            if (d <= st) {
                c.x = c.tx;
                c.y = c.ty;
                c.wait = _rnd(c.pause[0], c.pause[1]);
                continue;
            }
            c.x += dx / d * st;
            c.y += dy / d * st / 2;
            if (Math.abs(dx) > 0.3) c.face = dx > 0 ? 1 : -1;
            if (!c.jelly && Math.random() < dt * (sp > 3 ? 10 : 3))
                _disturb(c.x - c.face * 2, c.y, sp > 3 ? 14 : 6);
        }
    }

    function _render() {
        const W = cols, H = rows, cur = _cur, t = _t;
        const ch = new Array(W * H), cl = new Uint8Array(W * H);
        const ax = new Float32Array(W);
        for (let x = 0; x < W; x++) ax[x] = Math.sin(x * 0.23 + t * 0.55);
        for (let y = 0; y < H; y++) {
            const by = Math.sin(y * 0.47 - t * 0.4);
            const sy = y * 2 + 1;
            for (let x = 0; x < W; x++) {
                const si = sy * W + x;
                let slope = cur[si + W] - cur[si - W];
                if (x > 0 && x < W - 1) slope += cur[si + 1] - cur[si - 1];
                const v = Math.abs(slope * 0.03 + amb * (0.27 * ax[x] * by + 0.16 * Math.sin(x * 0.09 - y * 0.31 + t * 0.8)));
                let k = 0;
                while (k < 5 && v > rampT[k]) k++;
                ch[y * W + x] = rampCh[k];
                cl[y * W + x] = rampCol[k];
            }
        }

        // col 0 clears the cells
        function put(x, y, text, col) {
            if (y < 0 || y >= H) return;
            for (let k = 0; k < text.length; k++) {
                if (x + k < 0 || x + k >= W) continue;
                ch[y * W + x + k] = text[k];
                cl[y * W + x + k] = text[k] === " " ? 0 : col;
            }
        }

        for (const c of _cr) {
            const s = _sprite(c), w = _width(s);
            const bx = Math.round(c.x - w / 2), by = Math.round(c.y - (s.length - 1) / 2);
            if (c.jelly) {
                for (let j = 0; j < s.length; j++) put(bx, by + j, "   ", 0);
                jellyX = bx;
                jellyY = by;
                jelly = s.join("\n");
                continue;
            }
            for (let j = 0; j < s.length; j++) put(bx, by + j, s[j], c.awake ? 2 : 1);
            if (!c.awake && Math.floor(t * 0.8) % 2)
                put(bx + w < W ? bx + w : bx - 1, by > 0 ? by - 1 : by, "z", 2);
        }

        const out = [];
        for (let col = 1; col <= 3; col++) {
            const lines = [];
            for (let y = 0; y < H; y++) {
                let line = "";
                for (let x = 0; x < W; x++) line += cl[y * W + x] === col ? ch[y * W + x] : " ";
                lines.push(line);
            }
            out.push(lines.join("\n"));
        }
        layers = out;
    }
}
