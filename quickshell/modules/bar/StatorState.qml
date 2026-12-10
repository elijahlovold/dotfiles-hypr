pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// `stator-rs --get-state`, polled once a second for every bar's Stator
// label. Stator is largely retired: whether `stator-rs` is installed is
// checked once at startup, and without it nothing is ever polled (the
// label stays empty, so its pill collapses).
Singleton {
    id: root

    property bool available: false
    property string output: ""

    function refresh() {
        if (root.available)
            proc.running = true;
    }

    Process {
        running: true
        command: ["sh", "-c", "command -v stator-rs"]
        onExited: code => root.available = code === 0
    }

    Process {
        id: proc
        command: ["stator-rs", "--get-state"]
        stdout: StdioCollector {
            id: collector
            onStreamFinished: root.output = collector.text.trim()
        }
    }

    Timer {
        interval: 1000
        running: root.available
        repeat: true
        triggeredOnStart: true
        onTriggered: proc.running = true
    }
}
