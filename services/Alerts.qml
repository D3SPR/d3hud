pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Counters shown as tags on the lock screen, always; a tag turns warn (or
// danger) once it's due. Read on refresh() (every lock).
//
//   update     days since the last full upgrade (pacman.log), due from 7
//   secretary  days since ~/.local/state/d3hud/secretary was last touched
//              (the secretary session touches it after a job), due from 14
//   failed     failed system + user units, danger from 1
//
// fleet is read at the same time for the night lock's pond (Tidepool):
// { hostname: online } from `tailscale status --json`, null when Tailscale
// can't be read. This machine is always online, and when two peers share a
// hostname (a reinstall next to its stale entry) the online one wins.
Singleton {
    id: root

    // [{ text, level }], level: "" | "warn" | "danger"
    property var items: []
    property var fleet: null

    readonly property int updateAfterDays: 7
    readonly property int fileAfterDays: 14

    function refresh() {
        probe.running = true;
        tailnet.running = true;
    }

    function _days(s) { return Math.floor((Date.now() / 1000 - s) / 86400); }

    Process {
        id: probe
        command: ["sh", "-c", `
            s="\${XDG_STATE_HOME:-$HOME/.local/state}/d3hud/secretary"
            u=$(grep -a 'starting full system upgrade' /var/log/pacman.log 2>/dev/null | tail -1 | cut -c2-25)
            echo "update $([ -n "$u" ] && date -d "$u" +%s)"
            [ -e "$s" ] && echo "filed $(stat -c %Y "$s")"
            echo "failed $(( $(systemctl --failed --no-legend --plain | wc -l) + $(systemctl --user --failed --no-legend --plain | wc -l) ))"
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = {};
                for (const l of text.split("\n")) {
                    const [k, n] = l.trim().split(" ");
                    if (k && n) v[k] = parseInt(n);
                }
                const out = [];
                if (v.update !== undefined) {
                    const d = root._days(v.update);
                    out.push({ text: "Update " + d + "d", level: d >= root.updateAfterDays ? "warn" : "" });
                }
                if (v.filed !== undefined) {
                    const d = root._days(v.filed);
                    out.push({ text: "Secretary " + d + "d", level: d >= root.fileAfterDays ? "warn" : "" });
                }
                if (v.failed !== undefined)
                    out.push({ text: "Failed " + v.failed, level: v.failed > 0 ? "danger" : "" });
                root.items = out;
            }
        }
    }

    Process {
        id: tailnet
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.BackendState !== "Running") throw "not running";
                    const out = {};
                    for (const p of Object.values(j.Peer || {})) {
                        const h = (p.HostName || "").toLowerCase();
                        out[h] = out[h] === true || p.Online === true;
                    }
                    out[(j.Self.HostName || "").toLowerCase()] = true;
                    root.fleet = out;
                } catch (e) {
                    root.fleet = null;
                }
            }
        }
    }
}
