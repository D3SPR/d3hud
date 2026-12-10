import QtQuick
import qs.config

// Builds one frame for the d3touchbar daemon: drawing commands, plus the
// spans that react to touch. Text is JetBrains Mono, 0.6 em per character.
//
// Rows are made of items, { w, draw(x) }, laid out left to right. An item
// with flex takes the space left over.
QtObject {
    id: pen

    readonly property var frame: ({ ops: [], hits: [] })
    property string pressed: ""

    readonly property int body: 30
    readonly property int large: 36
    readonly property int small: 26
    readonly property int glyph: 38

    function begin() { frame.ops = []; frame.hits = []; }
    function hex(c, a) {
        if (typeof c === "string") c = Qt.color(c);
        const h = v => Math.round(v * 255).toString(16).padStart(2, "0");
        return h(c.r) + h(c.g) + h(c.b) + h(a === undefined ? c.a : a);
    }
    // Emoji and scripts the font lacks are dropped, markup too.
    function clean(t) {
        return String(t || "").replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&")
            .replace(/[^ -~ -ӿḀ-῿‐-‧‰-⁞←-⋿]+/g, " ").replace(/\s+/g, " ").trim();
    }
    function width(t, size) { return t.length * size * 0.6; }
    function fit(t, size, w) {
        const n = Math.floor(w / (size * 0.6));
        return t.length <= n ? t : n < 2 ? "" : t.slice(0, n - 1).replace(/\s+$/, "") + "…";
    }

    function rect(x, y, w, h, c, a) {
        if (w > 0) frame.ops.push("R " + x.toFixed(1) + " " + y + " " + w.toFixed(1) + " " + h + " " + hex(c, a));
    }
    function text(x, t, o) {
        o = o || {};
        if (t) frame.ops.push("T " + x.toFixed(1) + " " + (o.size || body) + " " + (o.bold ? 700 : 400) + " " + (o.align || "l") + " " + hex(o.color || Theme.ink, o.alpha) + " " + t);
    }
    function icon(x, size, c, glyph) {
        frame.ops.push("I " + x.toFixed(1) + " " + size + " " + hex(c) + " " + glyph.charCodeAt(0).toString(16));
    }
    function clip(x, w) { frame.ops.push(x === undefined ? "C" : "C " + x.toFixed(1) + " " + Math.max(0, w).toFixed(1)); }
    function hit(x, w, id, act, drag) { frame.hits.push({ x: x, w: w, id: id, act: act, drag: drag || null }); }
    function keyboard(x, c) {
        const y = 15, w = 42, h = 30, t = 2.8;
        rect(x + 1, y + 1, w - 2, t, c); rect(x + 1, y + h - 1 - t, w - 2, t, c);
        rect(x + 1, y + 1, t, h - 2, c); rect(x + w - 1 - t, y + 1, t, h - 2, c);
        for (const k of [[9, 9, 3], [16, 9, 3], [23, 9, 3], [30, 9, 3], [9, 18, 3], [16, 18, 10], [30, 18, 3]])
            rect(x + k[0], y + k[1], k[2], t, c);
    }

    // ------------------------------------------------------------ items

    function tag(t, o) {
        o = o || {};
        const size = o.size || 23, h = o.h || 36, adv = size * 0.6 + 3;
        return { w: t.length * adv + 15, draw: x => {
            rect(x, 30 - h / 2, t.length * adv + 15, h, o.danger ? Theme.danger : Theme.accent);
            for (let i = 0; i < t.length; i++)
                text(x + 9 + i * adv, t[i], { size: size, bold: true, color: o.danger ? "#2b0704" : Theme.accentInk });
        } };
    }
    function label(t, o) {
        o = o || {};
        const size = o.size || body, full = width(t, size);
        const w = o.w || (o.max ? Math.min(o.max, full) : full);
        return { w: w, flex: o.flex, draw: (x, fw) => text(x, fit(t, size, (o.flex ? fw : w) + 1), o) };
    }
    // Bold text, then dim text in whatever is left.
    function pair(bold, dim) {
        return { w: 0, flex: true, draw: (x, fw) => {
            const b = fit(bold, body, fw + 1), bw = width(b, body);
            text(x, b, { bold: true });
            if (bw + 72 < fw) text(x + bw + 18, fit(dim, body, fw - bw - 17), { color: Theme.inkDim });
        } };
    }
    function space() { return { w: 0, flex: true, draw: () => {} }; }
    function bar(t) { return label(t, { color: Theme.inkFaint }); }
    function key(id, t, o, act) {
        o = o || {};
        const pad = o.pad === undefined ? 20 : o.pad;
        const iw = o.icon ? glyph + (t ? 12 : 0) : 0, w = pad * 2 + iw + width(t, body);
        return { w: w, draw: x => {
            const on = pressed === id, c = on ? Theme.accentInk : (o.color || Theme.ink);
            if (on) rect(x, 0, w, 60, Theme.accent);
            if (o.icon) icon(x + pad, glyph, c, o.icon);
            text(x + pad + iw, t, { color: c, bold: o.bold });
            hit(x, w, id, act);
        } };
    }
    // Equaliser; phase -1 holds it still.
    function wave(phase) {
        return { w: 51, draw: x => {
            for (let i = 0; i < 5; i++) {
                const h = phase < 0 ? 10 : 10 + 24 * Math.abs(Math.sin(phase * (0.55 + i * 0.13) + i * 1.9));
                rect(x + i * 11, (47 - h).toFixed(1), 7, h.toFixed(1), Theme.accent);
            }
        } };
    }
    function cells(n, on, c) {
        return { w: 0, flex: true, draw: (x, fw) => {
            const cw = (fw - (n - 1) * 4) / n;
            for (let i = 0; i < n; i++) rect(x + i * (cw + 4), 13, cw, 34, i < on ? c : "#1d1f1c");
        } };
    }

    function row(x, w, gap, items) {
        items = items.filter(i => i);
        const flexes = items.filter(i => i.flex).length;
        const rest = Math.max(0, w - items.reduce((s, i) => s + (i.flex ? 0 : i.w), 0) - gap * (items.length - 1));
        for (const i of items) {
            const iw = i.flex ? rest / flexes : i.w;
            i.draw(x, iw);
            x += iw + gap;
        }
    }
}
