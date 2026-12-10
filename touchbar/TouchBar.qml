import QtQuick
import Quickshell
import Quickshell.Io

// The Touch Bar. Nothing loads on a machine without one.
Scope {
    FileView {
        id: probe
        path: "/sys/class/backlight/appletb_backlight/max_brightness"
        printErrors: false
        onLoaded: bar.activeAsync = true
    }
    LazyLoader {
        id: bar
        Bar {}
    }
}
