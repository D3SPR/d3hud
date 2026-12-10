import QtQuick
import Quickshell.Services.UPower
import qs.config
import qs.components
import qs.services

// Battery: the charge over how long it has left (a blinking dot while it
// charges), and a caf tag while caffeine is on. The profile only shows when
// it isn't balanced. Entered: profile and caffeine.
Zone {
    id: root

    tag: "2"
    title: "power"
    hints: [["↑ ↓", "select"], ["← →", "change"], ["enter", "toggle"]]
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    readonly property var dev: UPower.displayDevice
    readonly property bool hasBattery: dev && dev.isLaptopBattery
    readonly property real pct: !dev ? 0 : dev.percentage > 1 ? dev.percentage / 100 : dev.percentage
    readonly property bool charging: dev && (dev.state === UPowerDeviceState.Charging || dev.state === UPowerDeviceState.PendingCharge)
    readonly property bool full: dev && dev.state === UPowerDeviceState.FullyCharged
    readonly property var profiles: PowerProfiles.hasPerformanceProfile
        ? [PowerProfile.PowerSaver, PowerProfile.Performance] : [PowerProfile.Balanced]
    function profileName(p) {
        return p === PowerProfile.Performance ? "perf" : p === PowerProfile.PowerSaver ? "saver" : "balanced";
    }
    function stepProfile(d) {
        const i = Math.max(0, profiles.indexOf(PowerProfiles.profile));
        PowerProfiles.profile = profiles[(i + d + profiles.length) % profiles.length];
    }
    function remaining() {
        const s = charging ? dev.timeToFull : dev.timeToEmpty;
        if (full) return "full";
        if (!s || s <= 0) return charging ? "charging" : "on battery";
        const h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60);
        return (h ? h + "h " : "") + m + "m " + (charging ? "to full" : "left");
    }

    function key(e) { return list.key(e); }

    Row {
        id: row
        spacing: 14

        Tag {
            visible: Caffeine.on
            anchors.verticalCenter: parent.verticalCenter
            text: "caf"
        }
        Readout {
            align: Qt.AlignRight
            value: root.hasBattery ? Math.round(root.pct * 100) + "%" : root.profileName(PowerProfiles.profile)
            valueColor: root.hasBattery && root.pct < 0.15 && !root.charging ? Theme.danger : Theme.ink
            label: !root.hasBattery ? "power mode"
                : root.remaining() + (PowerProfiles.profile !== PowerProfile.Balanced ? " · " + root.profileName(PowerProfiles.profile) : "")
            dot: root.charging ? Theme.accent : "transparent"
            blink: root.charging
        }
    }

    Pop {
        parent: root.overlay
        anchors.top: parent ? parent.top : undefined
        anchors.right: parent ? parent.right : undefined
        anchors.topMargin: root.overlay ? root.overlay.bandT + 18 : 0
        anchors.rightMargin: root.overlay ? root.overlay.bandS + 18 : 0
        title: "power"
        open: root.entered
        from: 0
        ItemList {
            id: list
            width: parent.width
            items: [
                { label: "profile", value: root.profileName(PowerProfiles.profile), lit: true,
                  left: root.profiles.length > 1 ? () => root.stepProfile(-1) : undefined,
                  right: root.profiles.length > 1 ? () => root.stepProfile(1) : undefined,
                  enter: () => root.stepProfile(1) },
                { label: "caffeine", value: Caffeine.on ? "on" : "off", lit: Caffeine.on,
                  enter: () => Caffeine.toggle(), left: () => Caffeine.toggle(), right: () => Caffeine.toggle() },
                { label: "battery", value: root.hasBattery ? Math.round(root.pct * 100) + "%  " + root.remaining() : "none", lit: false }
            ]
        }
    }
}
