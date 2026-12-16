pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// State of a hold-to-talk dictation (Super+B), drawn as DictateOrb around
// the cursor by each screen's OverlayHost.
//
// hypr/hyprland/dictate.lua sends `custom>>dictate:start x y`, `move x y`
// and `stop` on socket2 (global logical coords) while the key is held;
// scripts/hypr-dictate reports how it ended once Phonon-2 is done:
//   qs ipc call dictate finish done|empty|error
//
// phase: idle -> listening -> processing -> done|empty|error -> idle
Singleton {
    id: root

    property string phase: "idle"
    property point pos: Qt.point(0, 0)

    // How long the done/empty/error outro plays before going idle.
    readonly property int outroMs: 650
    // curl gives up after 60 s; never leave a spinner behind if the script
    // dies without reporting.
    readonly property int processingTimeoutMs: 65000

    readonly property bool active: root.phase !== "idle"

    function finish(state) {
        if (root.phase === "idle")
            return;
        root.phase = ["done", "empty", "error"].includes(state) ? state : "error";
        processingTimeout.stop();
        outro.restart();
    }

    function handleCustom(data) {
        const parts = data.slice("dictate:".length).split(" ");
        switch (parts[0]) {
        case "start":
            outro.stop();
            root.pos = Qt.point(Number(parts[1]), Number(parts[2]));
            root.phase = "listening";
            break;
        case "move":
            root.pos = Qt.point(Number(parts[1]), Number(parts[2]));
            break;
        case "stop":
            if (root.phase === "listening") {
                root.phase = "processing";
                processingTimeout.restart();
            }
            break;
        }
    }

    Timer {
        id: outro
        interval: root.outroMs
        onTriggered: root.phase = "idle"
    }

    Timer {
        id: processingTimeout
        interval: root.processingTimeoutMs
        onTriggered: root.finish("error")
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom" && event.data.startsWith("dictate:"))
                root.handleCustom(event.data);
        }
    }

    IpcHandler {
        target: "dictate"

        function finish(state: string): void {
            root.finish(state);
        }
        function state(): string {
            return root.phase;
        }
    }
}
