pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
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
//
// Also runs DrivesPreview's actions (hypr-usb open/unmount/eject/...), so an
// action outlives the popup: the ones that open a window close the popup
// first, and a failure then has nowhere to show but a notification.
Singleton {
    id: root

    property var drives: []
    property var phones: []
    property string phoneMount: ""

    function refresh() {
        lister.request();
    }

    // ── Actions ──────────────────────────────────────────────────────────
    // Last status line ("" when the last action succeeded) and the device
    // the running / last failed action was about.
    property string status: ""
    property string busyPath: ""
    property string errorPath: ""
    readonly property bool busy: actionProc.running
    property string lastError: ""
    // Popup was closed for this action: report a failure as a notification.
    property bool notifyFailure: false

    function run(args, message, path, notifyFailure) {
        if (actionProc.running)
            return;
        root.status = message;
        root.lastError = "";
        root.busyPath = path ?? "";
        root.errorPath = "";
        root.notifyFailure = notifyFailure ?? false;
        root.exitCode = -1;
        root.stderrDone = false;
        actionProc.command = ["hypr-usb"].concat(args);
        actionProc.running = true;
    }

    // stderr's end and the exit can arrive in either order - settle once
    // both are in, so the status / notification carries the real error.
    property int exitCode: -1
    property bool stderrDone: false

    function settle() {
        if (root.exitCode < 0 || !root.stderrDone)
            return;
        const code = root.exitCode;
        root.status = code === 0 ? "" : (root.lastError || "Failed (exit " + code + ")");
        root.errorPath = code === 0 ? "" : root.busyPath;
        root.busyPath = "";
        if (code !== 0 && root.notifyFailure)
            Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Drives", "Drives", root.status]);
        root.refresh();
    }

    Process {
        id: actionProc
        stderr: StdioCollector {
            id: actionErr
            onStreamFinished: {
                const err = actionErr.text.trim();
                root.lastError = err.length > 0 ? err.split("\n").pop() : "";
                root.stderrDone = true;
                root.settle();
            }
        }
        onExited: code => {
            root.exitCode = code;
            root.settle();
        }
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
