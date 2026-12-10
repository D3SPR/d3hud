pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string thumbDir: home + "/.cache/d3hud/clip"
    readonly property int maxEntries: 200
    readonly property int thumbLimit: 24

    // Newest first. { id, raw, preview, isImage, thumb }
    property var entries: []

    property int _seq: 0

    // Writes thumbs for the first image entries; skips files already present.
    readonly property string _thumbScript: [
        'd="$1"; mkdir -p "$d" || exit 1; shift',
        'for id in "$@"; do',
        '  f="$d/$id.png"',
        '  if [ ! -s "$f" ]; then',
        '    if cliphist decode "$id" > "$f.$$.tmp" 2>/dev/null && mv -f "$f.$$.tmp" "$f"; then :',
        '    else rm -f "$f.$$.tmp"; continue; fi',
        '  fi',
        '  echo "$id"',
        'done'
    ].join("\n")

    function refresh() {
        // A newer refresh supersedes any list still in flight.
        const seq = ++_seq;
        _run(["cliphist", "list"], (out, err, code) => {
            if (seq !== _seq)
                return;
            if (code !== 0 && err.indexOf("please store") < 0)
                console.warn("clip: cliphist list failed: " + err.trim());
            root.entries = _parse(code === 0 ? out : "");
            _makeThumbs();
        });
    }

    function copy(id) {
        id = String(id);
        if (!/^\d+$/.test(id))
            return;
        Shell.spawn(["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", id]);
    }

    function remove(id) {
        const e = root.entries.find(x => x.id === String(id));
        if (!e)
            return;
        _run(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "sh", e.raw], () => refresh());
    }

    function wipe() {
        _run(["cliphist", "wipe"], () => refresh());
    }

    function _parse(out) {
        const thumbs = {};
        for (const e of root.entries)
            if (e.thumb)
                thumbs[e.id] = e.thumb;

        const result = [];
        for (const line of out.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab < 0)
                continue;
            const id = line.slice(0, tab);
            if (!/^\d+$/.test(id))
                continue;
            const text = line.slice(tab + 1);
            const isImage = text.startsWith("[[ binary data");
            result.push({
                id: id,
                raw: line,
                preview: isImage ? _imagePreview(text) : text,
                isImage: isImage,
                thumb: thumbs[id] || ""
            });
            if (result.length >= maxEntries)
                break;
        }
        return result;
    }

    // "[[ binary data 560 B png 1920x1080 ]]" -> "Image · png 1920x1080"
    function _imagePreview(text) {
        const m = text.match(/^\[\[ binary data (.*) \]\]$/);
        const tokens = m ? m[1].split(" ") : [];
        const fmt = tokens.find(t => /^[a-z][a-z0-9+.-]*$/.test(t)) || "";
        const dims = tokens.find(t => /^\d+x\d+$/.test(t)) || "";
        const detail = [fmt, dims].filter(t => t).join(" ");
        return detail ? "Image · " + detail : "Image";
    }

    function _makeThumbs() {
        const ids = [];
        let seen = 0;
        for (const e of root.entries) {
            if (!e.isImage)
                continue;
            if (++seen > thumbLimit)
                break;
            if (!e.thumb)
                ids.push(e.id);
        }
        if (ids.length === 0)
            return;

        _run(["sh", "-c", _thumbScript, "sh", thumbDir].concat(ids), out => {
            const ready = new Set(out.split("\n"));
            root.entries = root.entries.map(e => (e.isImage && !e.thumb && ready.has(e.id))
                ? Object.assign({}, e, { thumb: thumbDir + "/" + e.id + ".png" })
                : e);
        });
    }

    // One Process per call. Done when both stdout/stderr have closed and the
    // process has exited; the order of those events is not guaranteed.
    Component {
        id: jobComp

        Process {
            id: job

            property var callback: null
            property int _open: 3
            property string out: ""
            property string err: ""
            property int code: -1

            function _settle() {
                if (--_open > 0)
                    return;
                if (callback)
                    callback(out, err, code);
                Qt.callLater(() => job.destroy());
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    job.out = text;
                    job._settle();
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    job.err = text;
                    job._settle();
                }
            }
            onExited: (exitCode, exitStatus) => {
                job.code = exitCode;
                job._settle();
            }
        }
    }

    function _run(cmd, callback) {
        const p = jobComp.createObject(root, { command: cmd, callback: callback });
        p.running = true;
    }

    // Changes to the db trigger a debounced refresh. blockAllReads keeps the
    // whole db out of memory. A missing db is polled for, since a watch can't
    // be set on a file that doesn't exist yet.
    FileView {
        id: dbFile
        path: root.home + "/.cache/cliphist/db"
        watchChanges: true
        blockAllReads: true
        printErrors: false
        onFileChanged: debounce.restart()
        onLoaded: {
            if (root._dbMissing) {
                root._dbMissing = false;
                retry.stop();
                root.refresh();
            }
        }
        onLoadFailed: {
            root._dbMissing = true;
            retry.start();
        }
    }

    property bool _dbMissing: false

    Timer {
        id: retry
        interval: 2000
        repeat: true
        onTriggered: dbFile.reload()
    }

    Timer {
        id: debounce
        interval: 300
        onTriggered: root.refresh()
    }

    Component.onCompleted: refresh()
}
