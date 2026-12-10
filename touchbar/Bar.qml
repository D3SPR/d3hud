import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import qs.config
import qs.services

// The Touch Bar's two rows and its alerts, painted into frames for the
// d3touchbar daemon.
//
//   row one   three sliders, a slot for whatever is going on, battery, clock
//   row two   the workspace's columns, tap to focus
//   alert     borrows the whole bar: root prompt, battery, notification, job
//
// Tap Fn to switch rows (or put an alert away), twice for F1 to F12.
Item {
    id: root

    // ------------------------------------------------------------ what shows

    property bool rowTwo: false
    property bool fkeys: false
    readonly property bool locked: Shell.locked
    readonly property string view: locked ? "one" : alert ? "alert-" + alert : rowTwo ? "two" : "one"
    property int nextRoll: 0
    property real viewAt: 0
    onViewChanged: {
        nextRoll = view === "one" || (view === "two" && _last.startsWith("alert")) ? -1 : 1;
        _last = view;
        viewAt = Date.now();
        release(-1);
    }
    property string _last: "one"

    readonly property string alert: Auth.active && !authHidden ? "root"
        : lowBattery && !lowHidden ? "low"
        : call ? "call"
        : job ? "job" : ""

    readonly property string slot: locked ? ""
        : notif ? "notif"
        : drivePop ? "drive"
        : Portal.active ? "portal"
        : Recorder.recording ? "rec"
        : Stopwatch.active ? "watch"
        : mediaShown ? "media"
        : drive ? "drive" : ""

    // ------------------------------------------------------------ alerts

    property bool authHidden: false
    Connections {
        target: Auth
        function onActiveChanged() { root.authHidden = false; }
    }

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat !== null && bat.ready && bat.isPresent
    readonly property real level: !hasBattery ? 0 : bat.percentage > 1 ? bat.percentage / 100 : bat.percentage
    readonly property int pct: Math.round(level * 100)
    readonly property bool charging: hasBattery && (bat.state === UPowerDeviceState.Charging || bat.state === UPowerDeviceState.PendingCharge || bat.state === UPowerDeviceState.FullyCharged)
    readonly property bool lowBattery: hasBattery && !charging && pct <= 10
    property bool lowHidden: false
    onChargingChanged: lowHidden = false

    property int notifKey: -1
    property int callKey: -1
    readonly property var notif: Notifs.history.find(e => e.key === notifKey) ?? null
    readonly property var call: Notifs.history.find(e => e.key === callKey) ?? null
    function answers(e) { return e.actions.filter(a => a.identifier !== "default" && clean(a.text)); }
    function clean(t) { return pen.clean(t); }
    function open(e) {
        if (e.actions.some(a => a.identifier === "default")) Notifs.invoke(e.key, "default");
        else Shell.openHudAt("notifs");
        notifKey = callKey = -1;
    }
    Connections {
        target: Notifs
        function onArrived(e) {
            if (Notifs.dnd || root.locked) return;
            if (e.urgency === 2 || root.answers(e).length) { root.callKey = e.key; callTimer.restart(); }
            else { root.notifKey = e.key; notifTimer.restart(); }
        }
    }
    Timer { id: notifTimer; interval: 8000; onTriggered: root.notifKey = -1 }
    Timer { id: callTimer; interval: root.call && root.call.urgency === 2 ? 30000 : 15000; onTriggered: root.callKey = -1 }
    onLockedChanged: if (locked) { notifKey = callKey = -1; job = null; }

    // { cmd, secs, code, window, reboot, sure }
    property var job: null
    property var _jobNext: null
    Connections {
        target: Shell
        function onJobDone(cmd, secs, code, pid) {
            const w = Niri.windows.filter(x => x.pid === pid);
            if (root.locked || w.some(x => x.is_focused)) return;
            root._jobNext = { cmd: root.clean(cmd), secs: secs, code: code, window: w.length ? w[0].id : -1, reboot: false, sure: false };
            if (/^\s*(sudo\s+|run0\s+)?(pacman|yay|paru)\b/.test(cmd)) kernelCheck.running = true;
            else root._showJob();
        }
    }
    function _showJob() { job = _jobNext; jobTimer.restart(); }
    Process {
        id: kernelCheck
        command: ["sh", "-c", "test -d /usr/lib/modules/$(uname -r)"]
        onExited: code => { if (root._jobNext) { root._jobNext.reboot = code !== 0; root._showJob(); } }
    }
    Timer { id: jobTimer; interval: 12000; onTriggered: root.job = null }
    function reboot() {
        if (job.sure) { job = null; Quickshell.execDetached(["systemctl", "reboot"]); return; }
        job = Object.assign({}, job, { sure: true });
        jobTimer.restart();
    }
    function span(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
        return h ? h + "h " + m + "m" : m ? m + "m " + (s % 60) + "s" : s + "s";
    }

    function dismiss() {
        if (alert === "root") authHidden = true;
        else if (alert === "low") lowHidden = true;
        else if (alert === "call") callKey = -1;
        else if (alert === "job") job = null;
    }

    // ------------------------------------------------------------ the slot

    // A paused player stays a little while, so play is still there.
    readonly property bool playing: Media.present && Media.player.isPlaying
    property bool mediaShown: false
    onPlayingChanged: { if (playing) mediaShown = true; else mediaTimer.restart(); }
    Timer { id: mediaTimer; interval: 60000; onTriggered: if (!root.playing) root.mediaShown = false }
    Connections {
        target: Media
        function onPresentChanged() { if (!Media.present) root.mediaShown = false; }
    }

    readonly property var plugged: Drives.drives.filter(d => !d.optical || d.hasMedia)
    readonly property var drive: plugged.find(d => d.key === driveKey) ?? (plugged.length ? plugged[0] : null)
    property string driveKey: ""
    property bool drivePop: false
    property string driveOpen: ""
    property var _seen: null
    onPluggedChanged: {
        const keys = plugged.map(d => d.key);
        const fresh = _seen ? keys.filter(k => !_seen.includes(k)) : [];
        _seen = keys;
        if (fresh.length) { driveKey = fresh[0]; drivePop = true; driveTimer.restart(); }
        else if (!keys.includes(driveKey)) drivePop = false;
        const d = plugged.find(d => d.key === driveOpen);
        if (d && d.mount) { driveOpen = ""; Drives.open(d); }
    }
    Timer { id: driveTimer; interval: 8000; onTriggered: root.drivePop = false }
    function openDrive(d) {
        if (d.mount) { Drives.open(d); return; }
        driveOpen = d.key;
        Drives.mount(d);
    }

    readonly property bool withMedia: mediaShown && Media.present && (slot === "rec" || slot === "watch")
    readonly property int slotWidth: withMedia ? 740
        : ({ notif: 760, drive: 680, portal: 600, rec: 640, watch: 630, media: 500 })[slot] || 0
    property string _slotShown: ""
    onSlotChanged: if (slot) _slotShown = slot
    property real slotW: slotWidth
    Behavior on slotW { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }

    function slotItems(s) {
        const p = Media.player, m = Media.present ? [
            pen.wave(playing && awake ? phase : -1),
            pen.label(clean(p.trackTitle) || clean(p.identity) || "playing", { flex: true }),
            pen.key("play", "", { icon: playing ? Icons.pause : Icons.play, pad: 10 }, () => p.togglePlaying()),
            pen.key("next", "", { icon: Icons.next, pad: 6 }, () => p.next())
        ] : [];
        const rec = Recorder.recording ? Stopwatch.format(tick - Recorder.startedAt, false) : "";
        if (s === "rec") return withMedia ? [
            pen.tag("REC", { danger: true }), pen.label(rec, { bold: true, color: Theme.danger }),
            pen.key("stop", "", { icon: Icons.stop, color: Theme.danger, pad: 10 }, () => Recorder.stop()), pen.bar("│")].concat(m)
        : [ pen.tag("REC", { danger: true }), pen.label(rec, { size: pen.large, bold: true, color: Theme.danger, w: 160 }),
            pen.label(Recorder._mode, { color: Theme.inkDim }), pen.space(),
            pen.key("stop", "stop", { icon: Icons.stop, color: Theme.danger }, () => Recorder.stop()) ];
        if (s === "watch") {
            const go = pen.key("sw", "", { icon: Stopwatch.running ? Icons.pause : Icons.play, pad: withMedia ? 10 : 20 }, () => Stopwatch.toggle());
            return withMedia ? [ pen.tag("SW"), pen.label(Stopwatch.format(Stopwatch.elapsed, false), { bold: true }), go, pen.bar("│") ].concat(m)
            : [ pen.tag("SW"), pen.label(Stopwatch.format(Stopwatch.elapsed, awake), { size: pen.large, bold: true, w: 200 }), go,
                pen.key("lap", "lap", { color: Theme.inkDim }, () => Stopwatch.lap()),
                pen.key("reset", "", { icon: Icons.reset, color: Theme.inkDim }, () => Stopwatch.reset()) ];
        }
        if (s === "media") return m;
        if (s === "notif" && notif) {
            const e = notif;
            return [ pen.tag("MSG"), pen.pair(clean(e.summary) || clean(e.appName), clean(e.body)),
                pen.key("open" + e.key, "open", {}, () => root.open(e)),
                pen.key("x" + e.key, "", { icon: Icons.x, color: Theme.inkDim }, () => Notifs.dismiss(e.key)) ];
        }
        if (s === "drive" && drive) {
            const d = drive, busy = Drives.busy === d.path;
            return [ pen.tag(d.optical ? "CD" : "USB"), pen.pair(clean(d.name), clean(d.size)),
                pen.key("open" + d.key, "open", { color: busy ? Theme.inkFaint : Theme.ink }, () => { if (!busy) root.openDrive(d); }),
                pen.key("eject" + d.key, "eject", { color: busy ? Theme.inkFaint : Theme.ink }, () => { if (!busy) Drives.eject(d); }) ];
        }
        if (s === "portal") return [ pen.tag("NET"), pen.label(clean(Portal.network), { flex: true }),
            pen.key("portal", "sign in", { color: Theme.accent, bold: true }, () => Portal.open()) ];
        return [];
    }

    // ------------------------------------------------------------ clocks

    property var now: new Date()
    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: { root.now = new Date(); interval = 5000 - Date.now() % 5000 + 5; }
        Component.onCompleted: interval = 5000 - Date.now() % 5000 + 5
    }
    property real tick: Date.now()
    Timer { interval: 1000; repeat: true; running: Recorder.recording; triggeredOnStart: true; onTriggered: root.tick = Date.now() }
    property real phase: 0
    Timer { interval: 140; repeat: true; running: root.playing && root.awake && link.connected && root.view === "one"; onTriggered: root.phase += 0.9 }
    property bool blink: true
    Timer { interval: 530; repeat: true; running: root.view === "alert-root"; onTriggered: root.blink = !root.blink }

    IdleMonitor { id: idleSoon; timeout: 60; respectInhibitors: false }
    IdleMonitor { id: idleLong; timeout: 120; respectInhibitors: false }
    readonly property int light: alert ? 2 : idleLong.isIdle ? 0 : idleSoon.isIdle ? 1 : 2
    readonly property bool awake: !idleSoon.isIdle
    onLightChanged: send("B " + light + "\n")

    // ------------------------------------------------------------ sliders

    readonly property var sliders: [
        { id: "bri", value: Osd.brightness, set: v => Osd.setBrightness(v) },
        { id: "kbd", value: KbdLight.level, set: v => KbdLight.set(v) },
        { id: "vol", value: Osd.muted ? 0 : Osd.volume, set: v => { if (Osd.muted && v > 0) Osd.toggleMute(); Osd.setVolume(v); } }
    ]
    property string dragId: ""
    property bool dragging: false
    property real dragV: 0
    property real dragFrom: 0
    property real dragX: 0
    property var dragSpan: [0, 1]   // the track's ends
    // Relative: touching doesn't move the level, the track's ends are 0 and 100.
    function dragTo(x) {
        const l = dragSpan[0], r = dragSpan[1], at = v => Math.max(l, Math.min(r, v));
        const e = at(x), s = at(dragX);
        dragV = Math.abs(x - dragX) < 3 ? dragFrom : e < s ? dragFrom * (e - l) / (s - l) : e > s ? dragFrom + (1 - dragFrom) * (e - s) / (r - s)
            : x < l ? 0 : x > r ? 1 : dragFrom;
        sliders.find(s => s.id === dragId).set(dragV);
    }
    function valueOf(s) { return dragId === s.id ? dragV : s.value; }
    function slider(x, w, s) {
        const v = valueOf(s), off = s.id === "vol" && Osd.muted;
        if (s.id === "kbd") pen.keyboard(x, Theme.inkDim);
        else pen.icon(x, pen.glyph, Theme.inkDim, s.id === "bri" ? Icons.sun : off ? Icons.speakerX : Icons.speakerHigh);
        const tx = x + (s.id === "kbd" ? 42 : pen.glyph) + 14;
        const tw = x + w - 68 - tx, held = dragging && dragId === s.id;
        pen.rect(tx, 29, tw, 2, Theme.inkFaint);
        pen.rect(tx, 28, tw * v, 4, off ? Theme.inkDim : Theme.accent);
        pen.rect(tx + tw * v - 6, 17, 12, 26, off ? Theme.inkDim : held ? Theme.accent : Theme.ink);
        pen.text(x + w, String(Math.round(v * 100)), { align: "r", bold: held });
        pen.hit(x - 20, w + 40, s.id, null, [tx, tx + tw]);
    }

    // ------------------------------------------------------------ rows

    function paintOne() {
        const right = 2000, time = Qt.formatTime(now, "HH:mm"), tw = pen.width(time, pen.large);
        const opened = Math.min(1, slotW / 400);
        pen.text(right, time, { size: pen.large, bold: true, align: "r" });
        pen.rect(right - tw, 50, tw * now.getSeconds() / 60, 3, Theme.accent);
        let x = right - tw;
        const date = Qt.formatDate(now, "ddd d").toLowerCase(), dw = (pen.width(date, pen.body) + 14) * (1 - opened);
        if (opened < 1) pen.text(x - 14, date, { align: "r", color: Theme.inkDim, alpha: 1 - opened });
        x -= dw + 52;
        if (hasBattery) {
            const t = pct + "%";
            x -= pen.width(t, pen.body);
            pen.text(x, t);
            x -= 84;
            pen.rect(x, 28, 70, 4, "#30332e");
            pen.rect(x, 28, 70 * level, 4, charging ? Theme.accent : pct <= 10 ? Theme.danger : Theme.ink);
            x -= 52;
        }
        if (slotW > 1) {
            const sx = x - slotW;
            pen.clip(sx, slotW);
            pen.rect(sx, 0, 2, 60, Theme.inkFaint);
            pen.row(sx + 30, (slotWidth || slotW) - 30, 18, slotItems(slot || _slotShown));
            pen.clip();
            x = sx - 40 * opened;
        }
        const w = (x - 8 - 80) / 3;
        for (let i = 0; i < 3; i++) slider(8 + i * (w + 40), w, sliders[i]);
    }

    // How far niri has scrolled, estimated the way it scrolls itself: just
    // enough to bring the focused column on screen.
    readonly property real screenW: Quickshell.screens.length ? Quickshell.screens[0].width : 1440
    readonly property int gapW: 10
    property real viewL: 0
    Behavior on viewL { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    readonly property var placed: {
        let x = 0;
        return Niri.columns.map(c => { const p = { c: c, x: x, w: c.width }; x += c.width + gapW; return p; });
    }
    property real _view: 0
    onPlacedChanged: {
        const end = placed.length ? placed[placed.length - 1].x + placed[placed.length - 1].w : 0;
        const f = placed.find(p => p.c.windows.some(w => w.is_focused));
        let v = Math.max(-gapW, Math.min(_view, end + gapW - screenW));
        if (f) {
            if (f.x - gapW < v || f.w + 2 * gapW > screenW) v = f.x - gapW;
            else if (f.x + f.w + gapW > v + screenW) v = f.x + f.w + gapW - screenW;
        }
        _view = viewL = v;
    }
    function appName(w) {
        const n = clean(w.app_id || w.title).split(".").filter(s => s);
        return (n.length ? n[n.length - 1] : "window").toLowerCase();
    }
    function paintTwo() {
        const ov = pen.key("overview", "overview", { color: Theme.inkDim }, () => Niri.overview());
        ov.draw(2008 - ov.w);
        let right = 2008 - ov.w - 32;
        for (const w of Niri.floating) {
            const t = pen.fit(appName(w), pen.small, 240), cw = pen.width(t, pen.small) + 28;
            right -= cw;
            box(right, cw, t, w.is_focused, w.is_urgent, "w" + w.id, w.id);
            right -= 10;
        }
        if (!placed.length && !Niri.floating.length) { pen.text(12, "no windows", { color: Theme.inkFaint }); return; }
        if (!placed.length) return;
        const left = 12, last = placed[placed.length - 1], total = last.x + last.w;
        const k = Math.min(0.3, (right - 24 - left) / Math.max(total, screenW));
        for (const p of placed) {
            const f = p.c.windows.find(w => w.is_focused);
            const top = f || p.c.windows.reduce((a, b) => _stamp(b) > _stamp(a) ? b : a);
            const n = p.c.windows.length;
            const more = n > 1 ? " +" + (n - 1) : "", w = p.w * k - 4;
            box(left + p.x * k, w, pen.fit(appName(top), pen.small, w - 24 - pen.width(more, pen.small)) + more, !!f, p.c.windows.some(w => w.is_urgent), "c" + top.id, top.id);
        }
        const vx = left + viewL * k, vw = screenW * k, c = Theme.ink;
        pen.rect(vx, 2, 2, 56, c); pen.rect(vx + vw - 2, 2, 2, 56, c);
        for (const y of [2, 56]) { pen.rect(vx, y, 14, 2, c); pen.rect(vx + vw - 14, y, 14, 2, c); }
    }
    function _stamp(w) { return w.focus_timestamp ? w.focus_timestamp.secs + w.focus_timestamp.nanos / 1e9 : 0; }
    function box(x, w, t, on, urgent, id, win) {
        const lit = on || pen.pressed === id;
        pen.rect(x, 7, w, 46, lit ? Theme.accent : "#1b1d1a");
        pen.text(x + 14, pen.fit(t, pen.small, w - 24), { size: pen.small, bold: lit, color: lit ? Theme.accentInk : urgent ? Theme.danger : Theme.inkDim });
        pen.hit(x - 5, w + 10, id, () => Niri.focusWindow(win));
    }

    function paintAlert() {
        const big = { size: 28, h: 46 }, err = { size: 28, h: 46, danger: true };
        let items = [];
        if (alert === "root") {
            const cmd = clean(Auth.command);
            items = [ pen.tag("ROOT", err), pen.label(clean(Auth.reason || Auth.what), { bold: true, max: 760 }),
                pen.label(cmd ? "$ " + cmd : "", { size: pen.small, color: Theme.inkDim, flex: true }),
                pen.label("type your password", { color: Theme.inkDim }),
                { w: 18, draw: x => { if (blink) pen.rect(x, 12, 18, 36, Theme.accent); } },
                pen.key("cancel", "cancel", { color: Theme.danger }, () => Auth.cancel()) ];
        } else if (alert === "low") {
            const m = Math.round((bat.timeToEmpty || 0) / 60);
            items = [ pen.tag(pct + "%", err), pen.cells(48, Math.round(level * 48), Theme.danger),
                m > 0 ? pen.label(m + "m left", { color: Theme.inkDim }) : null,
                PowerProfiles.profile !== PowerProfile.PowerSaver ? pen.key("saver", "power saver", { color: Theme.accent, bold: true },
                    () => { PowerProfiles.profile = PowerProfile.PowerSaver; root.dismiss(); }) : null,
                pen.key("dismiss", "dismiss", { color: Theme.inkDim }, () => root.dismiss()) ];
        } else if (alert === "call") {
            const e = call, acts = answers(e).slice(0, 2);
            items = [ pen.tag(pen.fit(clean(e.appName) || "MSG", 10, 84).toUpperCase(), e.urgency === 2 ? err : big),
                pen.pair(clean(e.summary), clean(e.body)) ].concat(
                acts.map((a, i) => pen.key("a" + e.key + a.identifier, pen.fit(clean(a.text).toLowerCase(), pen.body, 324), { color: i ? Theme.ink : Theme.accent, bold: !i },
                    () => { Notifs.invoke(e.key, a.identifier); root.callKey = -1; })),
                acts.length ? [] : [ pen.key("open" + e.key, "open", { color: Theme.accent, bold: true }, () => root.open(e)) ],
                [ pen.key("later", "later", { color: Theme.inkDim }, () => root.dismiss()) ]);
        } else if (alert === "job") {
            const j = job;
            items = [ pen.tag(j.code ? "FAIL" : "DONE", j.code ? err : big),
                pen.pair(j.cmd, (j.code ? "exit " + j.code + ", " : "") + span(j.secs)),
                j.reboot ? pen.label("kernel changed", { color: Theme.inkDim }) : null,
                j.reboot ? pen.key("reboot" + j.sure, j.sure ? "reboot now?" : "reboot", { color: j.sure ? Theme.danger : Theme.accent, bold: true }, () => root.reboot()) : null,
                j.window >= 0 ? pen.key("show", "show", { color: j.reboot ? Theme.ink : Theme.accent, bold: !j.reboot }, () => { Niri.focusWindow(j.window); root.job = null; }) : null,
                pen.key("later", "later", { color: Theme.inkDim }, () => root.dismiss()) ];
        }
        pen.row(8, 1992, 24, items);
    }

    Pen { id: pen; pressed: root.pressed }
    property string pressed: ""
    property var hits: []

    // Repaints whenever anything it reads changes.
    readonly property string frame: {
        if (fkeys) return _sent;
        pen.begin();
        if (view === "one") paintOne();
        else if (view === "two") paintTwo();
        else paintAlert();
        hits = pen.frame.hits;
        return pen.frame.ops.join("\n");
    }
    property string _sent: ""
    onFrameChanged: if (!vsync.running) vsync.start()
    Timer { id: vsync; interval: 16; onTriggered: root.present() }
    function present() {
        if (fkeys || !link.connected || (frame === _sent && !nextRoll)) return;
        send("F " + nextRoll + "\n" + frame + "\nE\n");
        nextRoll = 0;
        _sent = frame;
    }
    function send(s) {
        if (!link.connected) return;
        link.write(s);
        link.flush();
    }

    // ------------------------------------------------------------ touch

    function press(x) {
        if (Date.now() - viewAt < 350) return;
        const h = hits.find(h => x >= h.x && x < h.x + h.w);
        if (!h) return;
        if (!h.drag) { pressed = h.id; return; }
        const s = sliders.find(s => s.id === h.id);
        dragFrom = dragV = valueOf(s);
        dragX = x;
        dragSpan = h.drag;
        dragId = h.id;
        dragging = Shell.barDragging = true;
    }
    function move(x) {
        if (dragging) { dragTo(x); return; }
        if (!pressed) return;
        const h = hits.find(h => h.id === pressed);
        if (!h || x < h.x - 20 || x >= h.x + h.w + 20) pressed = "";
    }
    function release(x) {
        if (dragging) {
            dragging = false;
            quiet.restart();
        }
        const h = x >= 0 && pressed ? hits.find(h => h.id === pressed) : null;
        pressed = "";
        if (h && h.act) h.act();
    }
    // brightnessctl and pipewire answer a moment after the last move
    Timer { id: quiet; interval: 300; onTriggered: if (!root.dragging) { Shell.barDragging = false; root.dragId = ""; } }

    // ------------------------------------------------------------ daemon

    property bool flipped: false
    function command(line) {
        const p = line.split(" "), x = Number(p[1]);
        if (p[0] === "down") press(x);
        else if (p[0] === "move") move(x);
        else if (p[0] === "up") release(x);
        else if (p[0] === "fn") {
            flipped = false;
            if (locked) return;
            if (alert) { dismiss(); return; }
            rowTwo = !rowTwo;
            flipped = true;
        } else if (p[0] === "fn2") {
            if (flipped) rowTwo = !rowTwo;
            flipped = false;
        } else if (p[0] === "frow") {
            release(-1);
            fkeys = x === 1;
            if (!fkeys) { _sent = ""; vsync.restart(); }
        }
    }

    Socket {
        id: link
        path: Quickshell.env("D3TB_SOCKET") || "/run/d3touchbar/sock"
        parser: SplitParser { onRead: line => root.command(line) }
        onConnectionStateChanged: {
            root._sent = "";
            root.fkeys = false;
            root.nextRoll = 0;
            root.release(-1);
            if (connected) { root.send("B " + root.light + "\n"); vsync.restart(); }
        }
    }
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: !link.connected
        onRunningChanged: interval = 1000
        onTriggered: {
            interval = Math.min(10000, interval * 2);
            link.connected = true;
        }
    }
}
