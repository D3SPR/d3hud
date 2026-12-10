pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

// The lock screen's state: locking and unlocking, the password, PAM, and
// the greeting typed out while you type. Drawn by lock/LockScreens.qml.
//
// Locking fades a cover over the live desktop first (a plain overlay
// window), then takes the real session lock once the cover is up; unlocking
// drops the session lock under the same cover and fades it away.
Singleton {
    id: root

    // What lock/LockScreens shows. sessionLocked drives WlSessionLock; the
    // cover is the overlay that plays the fade in ("in") and the fade out ("out").
    property bool sessionLocked: false
    property bool secure: false
    property bool coverShown: false
    property string coverMode: "in"
    property bool folding: false

    // rest: nothing typed. type: typing. ok: the password was right, fading
    // away.
    property string state: "rest"
    readonly property bool active: state !== "rest"
    // The corners layout: all day, and at night once you type. Otherwise
    // the big clock.
    readonly property bool spread: busy && (active || !night)
    property string typed: ""
    property bool checking: false
    property int submitted: 0       // blocks to keep showing after Enter
    property int wrongs: 0
    property bool caps: false
    signal wrong

    readonly property bool busy: sessionLocked || coverShown

    // clock
    readonly property date now: clock.date
    readonly property bool night: now.getHours() >= 22 || now.getHours() < 7
    readonly property string time: Qt.formatTime(now, "HH:mm")
    readonly property string date: Qt.formatDate(now, "dddd d MMMM")

    // the greeting, picked on the first key and shown while typing
    property string greeting: ""

    signal greetingPicked()
    readonly property string _user: (Quickshell.env("USER") || "you").toUpperCase()
    readonly property string _marker: Quickshell.env("XDG_RUNTIME_DIR") + "/d3hud-locked"

    function lock(now) {
        if (busy) return;
        _reset();
        Alerts.refresh();
        capsCheck.running = true;
        Quickshell.execDetached(["touch", _marker]);
        Shell._summon(() => Shell.closeAll());
        if (now) {
            sessionLocked = true;
        } else {
            coverMode = "in";
            coverShown = true;
            engage.restart();
        }
        giveUp.restart();
    }

    function _reset() {
        state = "rest";
        typed = "";
        checking = false;
        submitted = 0;
        wrongs = 0;
        folding = false;
        idle.stop();
    }

    // the cover is up: take the real lock
    Timer {
        id: engage
        interval: 750
        onTriggered: root.sessionLocked = true
    }

    // The compositor never confirmed the lock: back out, so lock.sh can fall
    // back to hyprlock.
    Timer {
        id: giveUp
        interval: 4000
        onTriggered: {
            if (root.secure) return;
            console.warn("d3hud: session lock not confirmed, giving up");
            root.sessionLocked = false;
            root.coverShown = false;
            root._reset();
            Quickshell.execDetached(["rm", "-f", root._marker]);
        }
    }

    onSecureChanged: {
        if (secure) {
            giveUp.stop();
            if (coverMode === "in") coverShown = false;
        }
    }

    // keys from whichever lock surface has focus
    function key(e) {
        if (!sessionLocked || state === "ok") return;
        const ctrl = e.modifiers & Qt.ControlModifier;
        if (e.key === Qt.Key_CapsLock) { capsCheck.running = true; return; }
        if (e.key === Qt.Key_Escape) { settle(); return; }
        if (checking) return;
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            if (typed.length) submit(); else wake();
        } else if (e.key === Qt.Key_Backspace) {
            typed = ctrl ? "" : typed.slice(0, -1);
            wake();
        } else if (ctrl && e.key === Qt.Key_U) {
            typed = "";
            wake();
        } else if (!ctrl && e.text.length && e.text.charCodeAt(0) >= 32) {
            if (typed.length < 256) typed += e.text;
            wake();
        }
    }

    function wake() {
        if (state === "rest") {
            state = "type";
            _pickGreeting();
        }
        idle.restart();
    }

    function settle() {
        if (checking || state === "ok") return;
        state = "rest";
        typed = "";
        wrongs = 0;
        idle.stop();
    }

    // ten seconds without a key: back to the clock
    Timer {
        id: idle
        interval: 10000
        onTriggered: root.settle()
    }

    function submit() {
        submitted = typed.length;
        checking = true;
        idle.stop();
        if (!pam.active && !pam.start()) {
            console.warn("d3hud: couldn't start PAM");
            _failed();
        }
    }

    function _failed() {
        checking = false;
        typed = "";
        wrongs++;
        wrong();
        idle.restart();
    }

    function _succeeded() {
        checking = false;
        typed = "";
        state = "ok";
        coverMode = "out";
        coverShown = true;
        unlockSoon.interval = 500;
        unlockSoon.restart();
    }

    // The cover (lock/LockView, mode "out") calls this once it has drawn a
    // frame, so the session lock drops with the cover already showing.
    function coverDrawn() {
        if (unlockSoon.running && unlockSoon.interval > 32) {
            unlockSoon.interval = 32;
            unlockSoon.restart();
        }
    }

    // drop the session lock under the cover: a frame after it's drawn, or
    // after half a second if it never says
    Timer {
        id: unlockSoon
        interval: 500
        onTriggered: {
            root.sessionLocked = false;
            root.folding = true;
            Quickshell.execDetached(["rm", "-f", root._marker]);
            done.restart();
        }
    }
    Timer {
        id: done
        interval: 1100
        onTriggered: {
            root.coverShown = false;
            root._reset();
        }
    }

    // pam_unix only (services/pam/lock): no faillock, keyring or other
    // modules that can stall the conversation.
    PamContext {
        id: pam
        configDirectory: Quickshell.shellPath("services/pam")
        config: "lock"
        onPamMessage: {
            if (responseRequired) respond(root.typed);
        }
        onCompleted: result => {
            if (result === PamResult.Success) root._succeeded();
            else root._failed();
        }
        onError: err => {
            console.warn("d3hud: PAM error", PamError.toString(err));
            root._failed();
        }
    }

    Process {
        id: capsCheck
        command: ["sh", "-c", "cat /sys/class/leds/*::capslock/brightness 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.caps = text.split("\n").some(l => l.trim() !== "" && l.trim() !== "0")
        }
    }

    // runs while locked
    SystemClock {
        id: clock
        enabled: root.busy
        precision: SystemClock.Minutes
    }

    function _pickGreeting() {
        const n = new Date();
        const h = n.getHours();
        greeting = h >= 5 && h < 12 ? "Good morning, " + _user
            : h >= 12 && h < 17 ? "Good afternoon, " + _user
            : h >= 17 && h < 22 ? "Good evening, " + _user
            : "Still up, " + _user + "?";
        greetingPicked();
    }

    // D3HUD restarted while the screen was locked: lock again straight away.
    FileView {
        path: root._marker
        printErrors: false
        onLoaded: {
            console.info("d3hud: was locked before restarting, locking again");
            root.lock(true);
        }
    }
}
