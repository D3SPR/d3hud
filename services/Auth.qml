pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit

// The polkit agent. run0, pkexec and apps asking for admin rights land here,
// and the island turns into a password prompt (IslandAuth).
Singleton {
    id: root

    readonly property var flow: agent.flow
    readonly property bool active: agent.isActive && flow !== null
    readonly property bool registered: agent.isRegistered

    // "Authentication is required to manage system services or other units."
    // becomes "manage system services or other units".
    readonly property string what: {
        const m = (flow ? flow.message : "").trim().replace(/\.$/, "");
        const short = m.replace(/^Authentication is (required|needed) (to|for) /i, "");
        return short || "admin rights";
    }

    // reason: set by ask-root (`qs ipc ... authReason`) just before run0.
    // command: the newest run0 / pkexec process's command line, read from ps,
    // or polkit's action id when an app asked directly.
    property string reason: ""
    property string command: ""

    function setReason(text) {
        reason = text;
        reasonExpiry.restart();
    }

    Timer {
        id: reasonExpiry
        interval: 30000
        onTriggered: if (!root.active) root.reason = ""
    }

    Process {
        id: findCommand
        command: ["sh", "-c", "ps -u \"$(id -u)\" -o args= --sort=-start_time | grep -E '^(/usr/s?bin/)?(run0|pkexec|systemd-run) ' | head -n 1"]
        stdout: StdioCollector {
            onStreamFinished: root.command = text.trim() || (root.flow ? root.flow.actionId : "")
        }
    }

    // A wrong password: set until the next attempt, and announced so the
    // island can shake.
    property bool failed: false
    signal wrong

    function submit(text) {
        if (!flow || !flow.isResponseRequired) return;
        failed = false;
        flow.submit(text);
    }
    function cancel() {
        if (flow) flow.cancelAuthenticationRequest();
    }

    // Whatever was open steps aside, and the prompt goes to the focused output.
    onActiveChanged: {
        failed = false;
        if (active) {
            command = "";
            findCommand.running = true;
            Shell._summon(() => Shell.closeAll());
        } else {
            reason = "";
        }
    }
    onRegisteredChanged: console.info("d3hud: polkit agent " + (registered ? "registered" : "not registered"))

    Connections {
        target: root.flow
        ignoreUnknownSignals: true
        function onAuthenticationFailed() { root.failed = true; root.wrong(); }
    }

    PolkitAgent { id: agent }
}
