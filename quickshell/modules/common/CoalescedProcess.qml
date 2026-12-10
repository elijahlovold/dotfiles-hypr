import QtQuick
import Quickshell
import Quickshell.Io

// A one-shot command re-run on request, with requests coalesced: one that
// arrives mid-run queues exactly one more run (so the last change is never
// missed), and `debounce` > 0 first gathers a burst of requests (udev fires
// several events per plug-in) into one. Each run's stdout arrives as
// `finished(text)`.
//
//   CoalescedProcess {
//       id: lister
//       command: ["hypr-usb", "list"]
//       debounce: 400
//       onFinished: text => root.apply(text)
//   }
//   lister.request()   // or lister.run() to skip the debounce
Scope {
    id: root

    property var command: []
    property int debounce: 0
    readonly property bool running: proc.running

    signal finished(string text)

    property bool _pending: false

    function request() {
        if (root.debounce > 0)
            timer.restart();
        else
            root.run();
    }

    function run() {
        timer.stop();
        if (proc.running)
            root._pending = true;
        else
            proc.running = true;
    }

    Process {
        id: proc
        command: root.command
        stdout: StdioCollector {
            id: out
            onStreamFinished: root.finished(out.text)
        }
        onExited: {
            if (root._pending) {
                root._pending = false;
                proc.running = true;
            }
        }
    }

    Timer {
        id: timer
        interval: root.debounce
        onTriggered: root.run()
    }
}
