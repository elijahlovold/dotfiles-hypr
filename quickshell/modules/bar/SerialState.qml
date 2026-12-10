pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

// Connected USB-serial boards (ttyUSB*/ttyACM*, i.e. anything that showed
// up because a dev board/programmer got plugged in), re-listed only when a
// tty device comes or goes - no polling. Singleton so every bar shares one
// watcher.
Singleton {
    id: root

    property var devices: []

    CoalescedProcess {
        id: lister
        command: ["sh", "-c", "ls /dev/ttyUSB* /dev/ttyACM* 2>/dev/null"]
        onFinished: text => {
            const t = text.trim();
            const list = t.length > 0 ? t.split("\n") : [];
            if (JSON.stringify(list) !== JSON.stringify(root.devices))
                root.devices = list;
        }
    }

    WatchedProcess {
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=tty"]
        onRead: lister.request()
        // Resync anything missed while it was down.
        onRestarted: lister.request()
    }

    Component.onCompleted: lister.run()
}
