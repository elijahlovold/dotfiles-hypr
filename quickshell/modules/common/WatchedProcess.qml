import QtQuick
import Quickshell
import Quickshell.Io

// A long-lived watcher (`udevadm monitor`, `findmnt --poll`, `x watch`)
// whose stdout lines arrive as `read`. It shouldn't exit; if it does it's
// brought back - after 2s, doubling on back-to-back failures up to 60s (a
// run that held for 30s was healthy and resets that) - and `restarted`
// fires so the owner can resync whatever it missed meanwhile.
//
//   WatchedProcess {
//       command: ["udevadm", "monitor", "--udev", "--subsystem-match=tty"]
//       onRead: line => root.refresh()
//       onRestarted: root.refresh()
//   }
Scope {
    id: root

    property var command: []
    // False stops the watcher (and any pending restart).
    property bool active: true

    signal read(string line)
    signal restarted

    property bool _waiting: false
    property int _failures: 0
    property real _startedAt: 0

    onActiveChanged: {
        if (!active) {
            retry.stop();
            _waiting = false;
        }
    }

    Process {
        id: proc
        command: root.command
        running: root.active && !root._waiting
        stdout: SplitParser {
            onRead: data => root.read(data)
        }
        onStarted: root._startedAt = Date.now()
        onExited: {
            if (!root.active)
                return;
            if (Date.now() - root._startedAt > 30000)
                root._failures = 0;
            retry.interval = Math.min(60000, 2000 * Math.pow(2, Math.min(root._failures, 5)));
            root._failures++;
            root._waiting = true;
            retry.restart();
        }
    }

    Timer {
        id: retry
        onTriggered: {
            root._waiting = false;
            root.restarted();
        }
    }
}
