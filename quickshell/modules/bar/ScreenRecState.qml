pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Recording state mirrored from scripts/hypr-screenrec, which owns the
// actual wl-screenrec process (so the keybind and the bar share one source
// of truth). The script pushes `qs ipc call screenrec refresh` whenever a
// recording starts or ends - no polling - and this re-reads its status.
// Singleton so the IpcHandler registers once rather than once per bar.
Singleton {
    id: root

    property bool recording: false
    property string file: ""
    property real startedAt: 0 // epoch seconds
    property var recent: []

    // A refresh mid-run queues one more, so the last change is never missed.
    function refresh() {
        statusProc.run();
    }

    function run(args) {
        Quickshell.execDetached(["hypr-screenrec"].concat(args));
    }

    CoalescedProcess {
        id: statusProc
        command: ["hypr-screenrec", "status"]
        onFinished: text => {
            const parts = text.trim().split("\t");
            root.recording = parts[0] === "recording";
            root.file = root.recording ? parts[1] : "";
            root.startedAt = root.recording ? Number(parts[2]) : 0;
            recentProc.run();
        }
    }

    CoalescedProcess {
        id: recentProc
        command: ["hypr-screenrec", "recent", "5"]
        onFinished: text => {
            const lines = text.trim();
            root.recent = lines.length > 0 ? lines.split("\n") : [];
        }
    }

    IpcHandler {
        target: "screenrec"

        function refresh(): void {
            root.refresh();
        }
    }

    Component.onCompleted: root.refresh()
}
