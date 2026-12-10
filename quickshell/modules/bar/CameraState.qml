pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.common

// V4L2 cameras for the Camera pill, through scripts/hypr-camera (device
// list, PipeWire default, controls as JSON) and v4l2-ctl (setting
// controls). The live view itself is QtMultimedia, in CameraPreview.
// Event-driven, no polling:
//   - the device list (and which one is PipeWire's default video source) is
//     re-read on video4linux udev events, on `pw-metadata -m` reporting a
//     video default change, and when PipeWire's set of video nodes changes
//     (a camera's node shows up a moment after its udev event)
//   - controls are read when the popup opens (refreshInfo) and after every
//     write, since one control can flip another (auto_exposure makes
//     exposure_time_absolute inactive)
// Singleton so every bar shares one set of watchers.
Singleton {
    id: root

    property var devices: [] // [{path, name, bus, pwId}]
    // PipeWire's default video source, as a /dev path ("" = none/unknown).
    property string defaultPath: ""
    // Last camera picked in the popup. Normally that also became the
    // PipeWire default, but a camera without a PipeWire node can only be
    // picked locally; an outside change of the default clears it.
    property string pickedPath: ""
    onDefaultPathChanged: root.pickedPath = ""
    // The camera the pill and popup act on: the pick, else the PipeWire
    // default, else the first capture device.
    readonly property var device: root.devices.find(d => d.path === root.pickedPath) ?? root.devices.find(d => d.path === root.defaultPath) ?? root.devices[0] ?? null
    readonly property string path: root.device?.path ?? ""

    property var controls: [] // see hypr-camera info
    property string infoPath: "" // device the controls belong to
    // Live-view format per device path, as CameraPreview's format key
    // ("WxH@fps"); unset = its default. Session only.
    property var formatChoice: ({})
    property bool mirror: true
    // Live view on/off (it lights the camera every time the popup opens).
    property bool live: true
    // Popups currently streaming, for the pill's "camera on" colour.
    property int streaming: 0

    function chooseFormat(key) {
        const choice = Object.assign({}, root.formatChoice);
        choice[root.path] = key;
        root.formatChoice = choice;
    }

    // ── Device list ──────────────────────────────────────────────────────
    function refresh() {
        lister.request();
    }

    CoalescedProcess {
        id: lister
        command: ["hypr-camera", "list"]
        debounce: 300
        onFinished: text => {
            try {
                const data = JSON.parse(text);
                root.devices = data.devices;
                root.defaultPath = data.default;
            } catch (e) {
                root.devices = [];
                root.defaultPath = "";
            }
        }
    }

    // Watchers shouldn't exit (pw-metadata does when PipeWire restarts);
    // they're brought back and resync.
    WatchedProcess {
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=video4linux"]
        onRead: line => {
            if (/video4linux/.test(line))
                root.refresh();
        }
        onRestarted: root.refresh()
    }

    WatchedProcess {
        command: ["pw-metadata", "-n", "default", "-m"]
        onRead: line => {
            if (/video\.source/.test(line))
                root.refresh();
        }
        onRestarted: root.refresh()
    }

    readonly property int videoNodeCount: Pipewire.nodes.values.filter(n => n.type === PwNodeType.VideoSource).length
    onVideoNodeCountChanged: root.refresh()

    // WirePlumber persists the choice, so it survives replugs and reboots.
    function setDefault(path) {
        root.pickedPath = path;
        if ((root.devices.find(d => d.path === path)?.pwId ?? -1) >= 0)
            Quickshell.execDetached(["hypr-camera", "set-default", path]);
    }

    // ── Controls ─────────────────────────────────────────────────────────
    function refreshInfo() {
        if (!root.path)
            return;
        if (infoProc.running) {
            root.infoPending = true;
            return;
        }
        infoProc.target = root.path;
        infoProc.command = ["hypr-camera", "info", root.path];
        infoProc.running = true;
    }
    property bool infoPending: false

    // Pending writes and their error belong to the camera being left: drop
    // them, or the next v4l2-ctl call would send them to the new one.
    onPathChanged: {
        root.queued = [];
        flush.stop();
        root.lastError = "";
        root.controls = [];
        root.infoPath = "";
        if (root.infoWanted > 0)
            root.refreshInfo();
    }

    // Number of open popups that want controls; info is only read while
    // someone is looking.
    property int infoWanted: 0

    Process {
        id: infoProc
        property string target: ""
        stdout: StdioCollector {
            id: infoOut
            onStreamFinished: {
                // A set that went out after this read started would be
                // overwritten by stale values; let the re-read land instead.
                if (root.queued.length > 0 || (setProc.running && setProc.target === root.path) || infoProc.target !== root.path)
                    return;
                try {
                    const data = JSON.parse(infoOut.text);
                    root.controls = data.controls;
                    root.infoPath = infoProc.target;
                } catch (e) {}
            }
        }
        onExited: {
            if (root.infoPending) {
                root.infoPending = false;
                root.refreshInfo();
            }
        }
    }

    // Writes are coalesced: a slider drag queues a value per move, and only
    // the latest per control goes out, in one v4l2-ctl call.
    property var queued: [] // [[name, value]]

    function setControl(name, value) {
        root.controls = root.controls.map(c => c.name === name ? Object.assign({}, c, {
                value: value
            }) : c);
        root.queued = root.queued.filter(q => q[0] !== name).concat([[name, value]]);
        if (!setProc.running)
            flush.restart();
    }

    function resetAll() {
        for (const c of root.controls)
            if (c.value !== c.default && !c.inactive)
                root.setControl(c.name, c.default);
    }

    // Restarted per queued value, so a drag goes out once it pauses rather
    // than as one v4l2-ctl per mouse move.
    Timer {
        id: flush
        interval: 40
        onTriggered: {
            if (root.queued.length === 0 || setProc.running)
                return;
            setProc.target = root.path;
            setProc.command = ["v4l2-ctl", "-d", root.path, "--set-ctrl=" + root.queued.map(q => q[0] + "=" + q[1]).join(",")];
            root.queued = [];
            setProc.running = true;
        }
    }

    Process {
        id: setProc
        // Device this write went to; the popup may have switched cameras
        // since (its own info read is already under way then).
        property string target: ""
        stderr: StdioCollector {
            id: setErr
            onStreamFinished: {
                if (setProc.target === root.path)
                    root.lastError = setErr.text.trim();
            }
        }
        onExited: {
            if (root.queued.length > 0)
                flush.restart();
            else if (setProc.target === root.path)
                root.refreshInfo();
        }
    }
    property string lastError: ""

    Component.onCompleted: lister.run()
}
