pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

// Every disk's filesystems + MTP phones from scripts/hypr-usb, re-listed
// only when something actually changes - no polling (fill levels can drift
// between events, so DrivesPreview also re-lists when it opens). Two
// long-lived watchers feed a short debounce (a single plug-in fires a burst
// of udev events):
//   - `udevadm monitor` for block/usb add/remove (drives, phones)
//   - `findmnt --poll` for mount table changes (udisksctl, aft-mtp-mount,
//     or anything else mounting/unmounting outside the bar)
// Singleton so both bars share one set of watchers.
Singleton {
    id: root

    property var drives: []
    property var phones: []
    property string phoneMount: ""

    function refresh() {
        lister.request();
    }

    // Only reassign what actually changed, so bindings (and the popup's
    // Repeaters) aren't re-evaluated for a re-list that found nothing new.
    function setIfChanged(prop, value) {
        if (JSON.stringify(root[prop]) !== JSON.stringify(value))
            root[prop] = value;
    }

    CoalescedProcess {
        id: lister
        command: ["hypr-usb", "list"]
        debounce: 400
        onFinished: text => {
            let data = null;
            try {
                data = JSON.parse(text);
            } catch (e) {}
            root.setIfChanged("drives", data?.drives ?? []);
            root.setIfChanged("phones", data?.phones ?? []);
            root.phoneMount = data?.phoneMount ?? "";
        }
    }

    // Watchers shouldn't exit; if one does it's brought back, and we resync
    // in case an event was missed in between.
    WatchedProcess {
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=block", "--subsystem-match=usb"]
        onRead: root.refresh()
        onRestarted: root.refresh()
    }

    WatchedProcess {
        command: ["findmnt", "--poll", "--noheadings", "--output", "ACTION"]
        onRead: root.refresh()
        onRestarted: root.refresh()
    }

    Component.onCompleted: lister.run()
}
