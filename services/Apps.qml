pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/d3hud"
    readonly property int maxResults: 40

    // { "<desktop id>": launch count }
    property var usage: ({})

    // The desktop index loads asynchronously; the first read is empty.
    property var _apps: []

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { root._reload(); }
    }

    function _reload() {
        root._apps = DesktopEntries.applications.values.filter(e => !e.noDisplay && e.name);
    }

    function query(text) {
        const q = String(text || "").trim().toLowerCase();
        const apps = _apps;

        if (q === "") {
            return apps
                .slice()
                .sort((a, b) => (usage[b.id] || 0) - (usage[a.id] || 0) || a.name.localeCompare(b.name))
                .slice(0, maxResults);
        }

        const terms = q.split(/\s+/);
        const scored = [];
        for (const e of apps) {
            const s = _score(e, q, terms);
            if (s > 0)
                scored.push({ e: e, s: s, u: usage[e.id] || 0 });
        }
        scored.sort((a, b) => (b.s - a.s) || (b.u - a.u) || a.e.name.localeCompare(b.e.name));
        return scored.slice(0, maxResults).map(x => x.e);
    }

    function launch(entry) {
        bumpUsage(entry.id);
        if (entry.runInTerminal)
            Shell.spawn(["alacritty", "-e"].concat(entry.command));
        else
            Shell.spawn(entry.command);
    }

    function bumpUsage(id) {
        const next = Object.assign({}, usage);
        next[id] = (next[id] || 0) + 1;
        usage = next;
        saveUsage();
    }

    function saveUsage() {
        usageFile.setText(JSON.stringify(usage));
    }

    // Every term must match somewhere; the best field match counts, with
    // name weighted highest.
    function _score(e, q, terms) {
        const fields = [[e.name, 1.0], [e.id, 0.8], [e.genericName, 0.75]];
        for (const k of (e.keywords || []))
            fields.push([k, 0.7]);

        let total = 0;
        for (const term of terms) {
            let best = 0;
            for (const [s, w] of fields)
                best = Math.max(best, _fuzzy(term, s) * w);
            if (best <= 0)
                return 0;
            total += best;
        }
        let score = total / terms.length;
        if (terms.length > 1)
            score = Math.max(score, _fuzzy(q, e.name));
        return score;
    }

    // q is lowercase. Tiers: exact 1000, prefix ~850-900, word-start
    // substring ~650-700, scattered subsequence capped at 500.
    function _fuzzy(q, s) {
        if (!s || !q)
            return 0;
        const sl = s.toLowerCase();
        if (sl === q)
            return 1000;
        if (sl.indexOf(q) === 0)
            return 900 - Math.min(sl.length - q.length, 100) * 0.5;

        for (let at = sl.indexOf(q); at >= 0; at = sl.indexOf(q, at + 1))
            if (_isBoundary(s, at))
                return 700 - Math.min(at, 100) * 0.5;

        let qi = 0, first = -1, prev = -2, run = 0, score = 0;
        for (let i = 0; i < sl.length && qi < q.length; i++) {
            if (sl[i] !== q[qi])
                continue;
            run = (i === prev + 1) ? run + 1 : 0;
            score += 10 + run * 5 + (_isBoundary(s, i) ? 8 : 0);
            if (first < 0)
                first = i;
            prev = i;
            qi++;
        }
        if (qi < q.length)
            return 0;
        score -= (prev - first + 1 - q.length) * 2 + first * 0.5;
        return Math.max(1, Math.min(500, score));
    }

    // Word start: after a non-alphanumeric, or at a lower-to-upper camel case step.
    function _isBoundary(s, i) {
        if (i === 0)
            return true;
        const p = s[i - 1];
        if (!/[A-Za-z0-9]/.test(p))
            return true;
        return /[a-z]/.test(p) && /[A-Z]/.test(s[i]);
    }

    function _parseUsage(t) {
        try {
            const v = JSON.parse(t);
            return (v && typeof v === "object") ? v : {};
        } catch (err) {
            return {};
        }
    }

    FileView {
        id: usageFile
        path: root.stateDir + "/apps.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: root.usage = root._parseUsage(text())
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", stateDir]);
        _reload();
    }
}
