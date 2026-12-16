pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import qs.modules.theme
import qs.modules.overlay

// Live camera view + camera picker + every V4L2 control the driver exposes,
// from Camera.qml. Docked (hover/right-click) it's a compact column, small
// view on top; floating (left-click, Super+P p) it's the big layout - large
// view on the left, settings on the right. Control state lives in
// CameraState; the view is QtMultimedia (ffmpeg backend, whose camera ids
// are the /dev/video paths, so it follows CameraState's pick).
//
// Picking a camera makes it PipeWire's default video source (like the
// sound popup's default sink/source rows). Controls are written live with
// v4l2-ctl, so the view shows the change straight away; a value off its
// driver default reads bright, inactive controls (e.g. exposure while auto
// exposure is on) are dimmed and locked.
//
// Keys: j/k/gg/G move; h/l adjust (sliders by ~2% of their range, menus
// cycle, toggles off/on); Enter/Space picks a camera, flips/runs the row,
// or opens the format dropdown (then j/k + Enter pick a format, h closes
// it); d resets the row to its default; o turns the live view on/off; m
// flips mirroring.
PillPopup {
    id: popup

    cardWidth: card.width
    cardHeight: card.height

    Component.onCompleted: {
        CameraState.infoWanted++;
        CameraState.refreshInfo();
    }
    // Stop the stream before going away, so the next popup (docked ->
    // floating swaps create it before this one is gone) can open the device.
    Component.onDestruction: {
        CameraState.infoWanted--;
        camera.active = false;
        if (popup.counted)
            CameraState.streaming--;
        popup.counted = false;
    }

    readonly property var controls: CameraState.infoPath === CameraState.path ? CameraState.controls : []
    readonly property var controlMap: {
        const m = {};
        for (const c of popup.controls)
            m[c.name] = c;
        return m;
    }
    // ── Grouping ─────────────────────────────────────────────────────────
    // Controls are grouped by what governs them rather than by the driver's
    // User/Camera split: each automatic mode heads its group, and the
    // settings it takes over sit under it, locked while it's in charge.
    // `when` says, from the master's value, when a member is yours to set.
    // UVC doesn't flag all of these inactive itself (gain is still writable
    // under auto exposure on a Logitech Brio, the camera just overwrites
    // it), hence the table. Old kernel names are listed alongside the new
    // ones; anything not listed lands in "Other", in driver order.
    readonly property var groups: [
        {
            title: "Exposure",
            master: ["auto_exposure", "exposure_auto"],
            // auto_exposure: 0 auto, 1 manual, 2 shutter priority (exposure
            // yours, gain auto), 3 aperture priority (both auto).
            members: [
                { names: ["exposure_time_absolute", "exposure_absolute"], when: v => v === 1 || v === 2 },
                { names: ["gain"], when: v => v === 1 },
                { names: ["exposure_dynamic_framerate", "exposure_auto_priority"], when: v => v !== 1 },
                { names: ["backlight_compensation"], when: v => v !== 1 }
            ],
            caption: v => v === 1 ? "manual: exposure time and gain are yours" : v === 2 ? "shutter priority: exposure time is yours, gain is auto" : "auto: the camera sets exposure time and gain"
        },
        {
            title: "White balance",
            master: ["white_balance_automatic", "white_balance_temperature_auto"],
            members: [
                { names: ["white_balance_temperature"], when: v => v === 0 }
            ],
            caption: v => v === 0 ? "manual: set the colour temperature" : "auto: the camera picks the colour temperature"
        },
        {
            title: "Focus",
            master: ["focus_automatic_continuous", "focus_auto"],
            members: [
                { names: ["focus_absolute"], when: v => v === 0 }
            ],
            caption: v => v === 0 ? "manual: set the focus distance" : "auto: the camera focuses"
        },
        {
            title: "Image",
            master: [],
            members: [
                { names: ["brightness", "contrast", "saturation", "sharpness", "hue", "gamma"] }
            ]
        }
    ]

    // name -> { master (control name), when } for every governed control.
    readonly property var rules: {
        const out = {};
        for (const g of popup.groups) {
            const master = g.master.find(n => popup.controlMap[n]);
            if (!master)
                continue;
            for (const m of g.members)
                if (m.when)
                    for (const n of m.names)
                        out[n] = { master: master, when: m.when };
        }
        return out;
    }

    // Shorter names for the known controls (indented rows have less room);
    // anything else shows its driver name with spaces.
    readonly property var labels: ({
            auto_exposure: "auto exposure",
            exposure_auto: "auto exposure",
            exposure_time_absolute: "exposure time",
            exposure_absolute: "exposure time",
            exposure_dynamic_framerate: "dynamic framerate",
            exposure_auto_priority: "dynamic framerate",
            backlight_compensation: "backlight comp.",
            white_balance_automatic: "auto white balance",
            white_balance_temperature_auto: "auto white balance",
            white_balance_temperature: "temperature",
            focus_automatic_continuous: "autofocus",
            focus_auto: "autofocus",
            focus_absolute: "focus distance",
            power_line_frequency: "anti-flicker"
        })

    // 0..1 ints (backlight_compensation on most webcams) are switches.
    function kindOf(c) {
        return c.type === "int" && c.min === 0 && c.max === 1 ? "bool" : c.type;
    }
    function lockedOf(c) {
        if (c.inactive)
            return true;
        const r = popup.rules[c.name];
        const m = r ? popup.controlMap[r.master] : null;
        return m ? !r.when(m.value) : false;
    }

    // Layout as [{title, group (index into groups, -1 = Other), master,
    // items: [{name, indent}]}] - plain data, since a Repeater model can't
    // carry the groups' functions, reassigned only
    // when the set of controls changes - a value change must not reset the
    // Repeaters, or every slider move would rebuild the rows and drop the
    // drag.
    property var layoutGroups: []
    property string layoutSig: ""
    onControlsChanged: {
        const sig = popup.controls.map(c => c.name).join("|");
        if (sig === popup.layoutSig)
            return;
        popup.layoutSig = sig;
        // Not controlMap: that binding may not have caught up yet here.
        const have = {};
        for (const c of popup.controls)
            have[c.name] = true;
        const placed = {};
        const out = [];
        for (let gi = 0; gi < popup.groups.length; gi++) {
            const g = popup.groups[gi];
            const items = [];
            const master = g.master.find(n => have[n]);
            if (master) {
                items.push({ name: master, indent: false });
                placed[master] = true;
            }
            for (const m of g.members)
                for (const n of m.names)
                    if (have[n] && !placed[n]) {
                        items.push({ name: n, indent: !!master });
                        placed[n] = true;
                    }
            if (items.length > 0)
                out.push({ title: g.title, group: gi, master: master ?? "", items: items });
        }
        const rest = popup.controls.filter(c => !placed[c.name]).map(c => ({ name: c.name, indent: false }));
        if (rest.length > 0)
            out.push({ title: "Other", group: -1, master: "", items: rest });
        popup.layoutGroups = out;
    }

    function shortLabel(s) {
        return s.replace(/ Mode$/, "");
    }
    function bigStep(c) {
        return Math.max(c.step, Math.round((c.max - c.min) / 50 / c.step) * c.step);
    }
    function clampTo(c, v) {
        v = Math.round((v - c.min) / c.step) * c.step + c.min;
        return Math.max(c.min, Math.min(c.max, v));
    }

    // ── Live view ────────────────────────────────────────────────────────
    MediaDevices {
        id: media
    }

    // QCameraDevice.id is a QByteArray, an ArrayBuffer in JS whose
    // String() is the text (a Uint8Array view of it comes out empty).
    // The ffmpeg backend's V4L2 ids are the /dev paths; the card name is
    // the fallback match.
    function devId(d) {
        return String(d.id);
    }
    readonly property var qtDevice: media.videoInputs.find(d => popup.devId(d) === CameraState.path) ?? media.videoInputs.find(d => d.description === CameraState.device?.name) ?? null

    // One entry per resolution + frame rate, biggest first.
    readonly property var formats: {
        const out = [];
        for (const f of popup.qtDevice?.videoFormats ?? []) {
            const fps = Math.round(f.maxFrameRate);
            const key = f.resolution.width + "x" + f.resolution.height + "@" + fps;
            if (!out.some(o => o.key === key))
                out.push({ key: key, width: f.resolution.width, height: f.resolution.height, fps: fps, format: f });
        }
        out.sort((a, b) => b.width * b.height - a.width * a.height || b.fps - a.fps);
        return out;
    }
    // Chosen format, else the widest at >= 24 fps that's no wider than
    // 1280 (plenty for the view, and cheap to decode), else the first.
    readonly property var format: {
        const chosen = popup.formats.find(f => f.key === CameraState.formatChoice[CameraState.path]);
        if (chosen)
            return chosen;
        return popup.formats.find(f => f.fps >= 24 && f.width <= 1280) ?? popup.formats.find(f => f.fps >= 24) ?? popup.formats[0] ?? null;
    }
    // Format dropdown: an inline list under the format row.
    property bool formatOpen: false
    function pickFormat(f) {
        CameraState.chooseFormat(f.key);
        popup.formatOpen = false;
        if (popup.cursorKey.startsWith("fmt:"))
            popup.cursorKey = "format";
    }
    function toggleFormatList() {
        popup.formatOpen = !popup.formatOpen && popup.formats.length > 0;
        if (popup.formatOpen && popup.keyboardActive && popup.format)
            popup.cursorKey = "fmt:" + popup.format.key;
        else if (!popup.formatOpen && popup.cursorKey.startsWith("fmt:"))
            popup.cursorKey = "format";
    }

    Camera {
        id: camera
        cameraDevice: popup.qtDevice ?? media.defaultVideoInput
        // A V4L2 camera streams to one opener at a time, so wait until no
        // other popup holds it.
        active: popup.streamWanted && CameraState.live && popup.qtDevice !== null && (popup.counted || CameraState.streaming === 0)
        onActiveChanged: popup.syncStreaming()
    }

    // Only once the formats are known; until then the backend's default.
    Binding {
        target: camera
        property: "cameraFormat"
        when: popup.format !== null
        value: popup.format?.format
    }

    CaptureSession {
        camera: camera
        videoOutput: videoOut
    }

    // Starting a camera blocks the GUI thread for a moment, so don't do it
    // mid-animation or for a popup nobody is looking at: wait for the open
    // animation to finish, and docked, for the cursor (or keyboard) to come
    // into the card - sweeping across the bar never opens the camera.
    // Latched: once started it runs until the popup closes.
    readonly property bool streamReady: popup.revealed && (popup.floating || popup.hovered)
    property bool streamWanted: false
    onStreamReadyChanged: if (popup.streamReady) popup.streamWanted = true

    property bool counted: false
    function syncStreaming() {
        if (camera.active === popup.counted)
            return;
        popup.counted = camera.active;
        CameraState.streaming += camera.active ? 1 : -1;
    }

    // ── Keyboard ─────────────────────────────────────────────────────────
    readonly property var entries: {
        const out = CameraState.devices.map(d => ({ key: "dev:" + d.path, device: d }));
        out.push({ key: "live" }, { key: "format" });
        if (popup.formatOpen)
            for (const f of popup.formats)
                out.push({ key: "fmt:" + f.key, fmt: f });
        out.push({ key: "mirror" });
        for (const g of popup.layoutGroups)
            for (const it of g.items)
                if (popup.controlMap[it.name])
                    out.push({ key: "ctl:" + it.name, control: popup.controlMap[it.name] });
        if (popup.controls.length > 0)
            out.push({ key: "reset" });
        return out;
    }
    property string cursorKey: ""
    readonly property string activeKey: popup.keyboardActive ? popup.cursorKey : ""
    readonly property int cursorIndex: popup.entries.findIndex(e => e.key === popup.cursorKey)
    readonly property var cursorEntry: popup.entries[popup.cursorIndex] ?? null

    function moveCursor(index) {
        if (popup.entries.length > 0)
            popup.cursorKey = popup.entries[Math.max(0, Math.min(popup.entries.length - 1, index))].key;
    }

    onKeyboardActivated: {
        if (popup.cursorIndex < 0)
            popup.moveCursor(popup.controls.length > 0 ? popup.entries.findIndex(e => e.control) : 0);
    }

    function adjust(c, dir, count) {
        if (!c || popup.lockedOf(c))
            return;
        const kind = popup.kindOf(c);
        if (kind === "bool") {
            CameraState.setControl(c.name, dir > 0 ? 1 : 0);
        } else if (kind === "menu") {
            const vals = c.options.map(o => o.value);
            const i = Math.max(0, vals.indexOf(c.value));
            CameraState.setControl(c.name, vals[(i + dir * count % vals.length + vals.length) % vals.length]);
        } else {
            CameraState.setControl(c.name, popup.clampTo(c, c.value + dir * count * popup.bigStep(c)));
        }
    }

    // Listed under the card while key hints are on (see KeyHelp).
    keyHints: [
        { key: "j/k", label: "move" },
        { key: "h/l", label: "adjust" },
        { key: "⏎", label: "toggle / pick" },
        { key: "d", label: "default" },
        { key: "o", label: "live" },
        { key: "m", label: "mirror" }
    ]

    onVimAction: (name, count) => {
        const e = popup.cursorEntry;
        switch (name) {
        case "down":
            popup.moveCursor(Math.max(popup.cursorIndex, 0) + count);
            break;
        case "up":
            popup.moveCursor(Math.max(popup.cursorIndex, 0) - count);
            break;
        case "top":
            popup.moveCursor(0);
            break;
        case "bottom":
            popup.moveCursor(popup.entries.length - 1);
            break;
        case "left":
        case "right": {
            const dir = name === "right" ? 1 : -1;
            if (e?.control)
                popup.adjust(e.control, dir, count);
            else if (e?.fmt || e?.key === "format")
                popup.formatOpen = dir > 0 && popup.formats.length > 0;
            else if (e?.key === "mirror")
                CameraState.mirror = dir > 0;
            else if (e?.key === "live")
                CameraState.live = dir > 0;
            break;
        }
        case "select":
        case "space":
            if (e?.device)
                CameraState.setDefault(e.device.path);
            else if (e?.key === "live")
                CameraState.live = !CameraState.live;
            else if (e?.key === "format")
                popup.toggleFormatList();
            else if (e?.fmt)
                popup.pickFormat(e.fmt);
            else if (e?.key === "mirror")
                CameraState.mirror = !CameraState.mirror;
            else if (e?.key === "reset")
                CameraState.resetAll();
            else if (e?.control && popup.kindOf(e.control) === "bool" && !popup.lockedOf(e.control))
                CameraState.setControl(e.control.name, e.control.value ? 0 : 1);
            else if (e?.control && popup.kindOf(e.control) === "menu")
                popup.adjust(e.control, 1, 1);
            break;
        case "key:d":
            if (e?.control && !popup.lockedOf(e.control))
                CameraState.setControl(e.control.name, e.control.default);
            break;
        case "key:o":
            CameraState.live = !CameraState.live;
            break;
        case "key:m":
            CameraState.mirror = !CameraState.mirror;
            break;
        }
    }

    // ── Pieces ───────────────────────────────────────────────────────────
    component RowFrame: Rectangle {
        id: frame
        property string rowKey: ""
        property bool hover: false
        readonly property bool isCursor: frame.rowKey !== "" && popup.activeKey === frame.rowKey
        width: parent?.width ?? 0
        radius: 4
        color: frame.hover || frame.isCursor ? Theme.hoverBg : "transparent"
        border.width: frame.isCursor ? 1 : 0
        border.color: Theme.accent
    }

    component Label: Text {
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 3
        elide: Text.ElideRight
    }

    component Toggle: Rectangle {
        id: toggle
        property bool on: false
        property bool interactive: true
        signal clicked
        width: 26
        height: 14
        radius: 7
        color: toggle.on ? Theme.accent : Theme.withAlpha(Theme.dimText, 0.35)
        Rectangle {
            x: toggle.on ? parent.width - width - 2 : 2
            anchors.verticalCenter: parent.verticalCenter
            width: 10
            height: 10
            radius: 5
            color: Theme.text
            Behavior on x {
                NumberAnimation { duration: 90 }
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: toggle.interactive
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.clicked()
        }
    }

    // One V4L2 control: label | input | value.
    component ControlRow: RowFrame {
        id: row
        required property var modelData // {name, indent}
        readonly property var c: popup.controlMap[row.modelData.name] ?? { name: row.modelData.name, label: "", section: "", type: "", min: 0, max: 1, step: 1, default: 0, value: 0, inactive: true, options: [] }
        readonly property string kind: popup.kindOf(row.c)
        readonly property bool locked: popup.lockedOf(row.c)
        readonly property bool changed: row.c.value !== row.c.default

        rowKey: "ctl:" + row.c.name
        height: row.kind === "menu" ? Math.max(24, chips.implicitHeight + 6) : 24
        opacity: row.locked ? 0.4 : 1
        hover: rowHover.hovered

        HoverHandler {
            id: rowHover
        }

        Label {
            id: nameLabel
            x: row.modelData.indent ? 18 : 6
            width: row.modelData.indent ? 138 : 150
            y: row.kind === "menu" ? 5 : (row.height - height) / 2
            text: popup.labels[row.c.name] ?? row.c.label
            color: row.changed ? Theme.text : Theme.dimText
        }

        Item {
            id: input
            anchors.left: nameLabel.right
            anchors.leftMargin: 8
            anchors.right: valueLabel.left
            anchors.rightMargin: 8
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            // int: slider with a tick at the driver default.
            Item {
                id: slider
                visible: row.kind === "int"
                anchors.fill: parent
                readonly property real frac: (row.c.value - row.c.min) / Math.max(1, row.c.max - row.c.min)
                readonly property real defFrac: (row.c.default - row.c.min) / Math.max(1, row.c.max - row.c.min)

                Rectangle {
                    id: track
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Theme.withAlpha(Theme.dimText, 0.35)
                    Rectangle {
                        width: parent.width * slider.frac
                        height: parent.height
                        radius: parent.radius
                        color: Theme.accent
                    }
                }
                Rectangle {
                    x: track.width * slider.defFrac - 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2
                    height: 10
                    color: Theme.dimText
                }
                Rectangle {
                    x: track.width * slider.frac - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10
                    height: 10
                    radius: 5
                    color: Theme.accent
                    border.color: Theme.pillBorder
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !row.locked && row.kind === "int"
                    cursorShape: Qt.PointingHandCursor
                    function setAt(x) {
                        CameraState.setControl(row.c.name, popup.clampTo(row.c, row.c.min + (x / width) * (row.c.max - row.c.min)));
                    }
                    onPressed: mouse => setAt(mouse.x)
                    onPositionChanged: mouse => {
                        if (pressed)
                            setAt(mouse.x);
                    }
                    onDoubleClicked: CameraState.setControl(row.c.name, row.c.default)
                    onWheel: wheel => popup.adjust(row.c, wheel.angleDelta.y > 0 ? 1 : -1, 1)
                }
            }

            Toggle {
                visible: row.kind === "bool"
                anchors.verticalCenter: parent.verticalCenter
                on: row.c.value !== 0
                interactive: !row.locked
                onClicked: CameraState.setControl(row.c.name, row.c.value ? 0 : 1)
            }

            Flow {
                id: chips
                visible: row.kind === "menu"
                width: parent.width
                y: 3
                spacing: 4
                Repeater {
                    model: row.kind === "menu" ? row.c.options : []
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool selected: chip.modelData.value === row.c.value
                        width: chipText.implicitWidth + 12
                        height: 18
                        radius: 4
                        color: chip.selected ? Theme.accent : (chipMa.containsMouse ? Theme.hoverBg : "transparent")
                        border.width: 1
                        border.color: chip.selected ? Theme.accent : Theme.withAlpha(Theme.dimText, 0.5)
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: popup.shortLabel(chip.modelData.label)
                            color: chip.selected ? Theme.pillBg : Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 5
                        }
                        MouseArea {
                            id: chipMa
                            anchors.fill: parent
                            enabled: !row.locked
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: CameraState.setControl(row.c.name, chip.modelData.value)
                        }
                    }
                }
            }
        }

        // Value, or the default to reset to; click resets.
        Label {
            id: valueLabel
            anchors.right: parent.right
            anchors.rightMargin: 6
            y: nameLabel.y
            width: 40
            horizontalAlignment: Text.AlignRight
            visible: row.kind === "int"
            text: row.c.value
            color: row.changed ? Theme.accent : Theme.dimText
            MouseArea {
                anchors.fill: parent
                enabled: !row.locked && row.changed
                cursorShape: row.changed ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: CameraState.setControl(row.c.name, row.c.default)
            }
        }
    }

    component SectionTitle: Text {
        width: parent?.width ?? 0
        color: Theme.dimText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 3
        topPadding: 8
        bottomPadding: 2
    }

    // A labelled row with a toggle (live view, mirror).
    component ToggleRow: RowFrame {
        id: trow
        required property string label
        property bool on: false
        signal toggled
        height: 24
        hover: trowHover.hovered
        HoverHandler {
            id: trowHover
        }
        Label {
            x: 6
            width: 150
            anchors.verticalCenter: parent.verticalCenter
            text: trow.label
            color: Theme.dimText
        }
        Toggle {
            x: 164
            anchors.verticalCenter: parent.verticalCenter
            on: trow.on
            onClicked: trow.toggled()
        }
    }

    // ── Layout ───────────────────────────────────────────────────────────
    // Docked: view stacked over the settings. Floating: view left,
    // settings right (the card is then scaled by the popup's zoom).
    Item {
        id: card

        readonly property int pad: 16
        readonly property int settingsWidth: 388
        readonly property int viewWidth: popup.floating ? 720 : card.settingsWidth
        readonly property real aspect: popup.format ? popup.format.height / popup.format.width : 9 / 16

        width: popup.floating ? card.viewWidth + card.settingsWidth + 3 * card.pad : card.settingsWidth + 2 * card.pad
        height: popup.floating ? Math.max(view.height, settings.implicitHeight) + 2 * card.pad : view.height + card.pad + settings.implicitHeight + 2 * card.pad

        Rectangle {
            id: view
            x: card.pad
            y: card.pad
            width: card.viewWidth
            height: Math.round(card.viewWidth * card.aspect)
            radius: 6
            color: "black"
            clip: true

            VideoOutput {
                id: videoOut
                anchors.fill: parent
                fillMode: VideoOutput.PreserveAspectFit
                visible: camera.active
                transform: Scale {
                    origin.x: videoOut.width / 2
                    xScale: CameraState.mirror ? -1 : 1
                }
            }

            Text {
                id: viewStatus
                readonly property bool failed: popup.qtDevice !== null && camera.error !== Camera.NoError
                visible: !camera.active || viewStatus.failed
                anchors.centerIn: parent
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: {
                    if (!CameraState.live)
                        return "live view off  (o)";
                    if (!popup.streamWanted)
                        return popup.floating ? "" : "move here for the live view";
                    if (!popup.qtDevice)
                        return CameraState.path ? CameraState.path + " not available to Qt\nQt sees: " + (media.videoInputs.map(d => popup.devId(d) + " (" + d.description + ")").join(", ") || "nothing") : "no camera";
                    if (viewStatus.failed)
                        return camera.errorString || "camera error";
                    return "starting…";
                }
                color: viewStatus.failed ? Theme.error : Theme.dimText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 3
            }

            // Click toggles the live view.
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: CameraState.live = !CameraState.live
            }
        }

        Column {
            id: settings
            x: popup.floating ? view.x + view.width + card.pad : card.pad
            y: popup.floating ? card.pad : view.y + view.height + card.pad
            width: card.settingsWidth
            spacing: 2

            Text {
                width: parent.width
                text: CameraState.device?.name ?? "Camera"
                elide: Text.ElideRight
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
                bottomPadding: 4
            }

            // Default video source picker - only worth a list with a choice.
            Repeater {
                model: CameraState.devices.length > 1 ? CameraState.devices : []
                delegate: RowFrame {
                    id: devRow
                    required property var modelData
                    readonly property bool isCurrent: devRow.modelData.path === CameraState.path
                    rowKey: "dev:" + devRow.modelData.path
                    height: 24
                    hover: devMa.containsMouse

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Text {
                            id: radio
                            text: String.fromCharCode(devRow.isCurrent ? 0xf192 : 0xf10c) // fa-dot-circle-o / fa-circle-o
                            color: devRow.isCurrent ? Theme.accent : Theme.dimText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 3
                        }
                        Label {
                            width: parent.width - radio.width - pathLabel.width - 16
                            text: devRow.modelData.name
                            color: devRow.isCurrent ? Theme.text : Theme.dimText
                        }
                        Label {
                            id: pathLabel
                            text: devRow.modelData.path.replace("/dev/", "") + (devRow.modelData.pwId < 0 ? "  (no pw)" : "")
                            color: Theme.dimText
                            font.pixelSize: Theme.fontSize - 5
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: devMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: CameraState.setDefault(devRow.modelData.path)
                    }
                }
            }

            SectionTitle {
                text: "Live view"
            }

            ToggleRow {
                rowKey: "live"
                label: "live"
                on: CameraState.live
                onToggled: CameraState.live = !CameraState.live
            }

            RowFrame {
                rowKey: "format"
                height: 24
                hover: formatMa.containsMouse
                Label {
                    x: 6
                    width: 150
                    anchors.verticalCenter: parent.verticalCenter
                    text: "format"
                    color: Theme.dimText
                }
                Label {
                    x: 164
                    anchors.verticalCenter: parent.verticalCenter
                    text: (popup.format ? "%1×%2 @ %3".arg(popup.format.width).arg(popup.format.height).arg(popup.format.fps) : "—")
                          + "   " + String.fromCharCode(popup.formatOpen ? 0xf0d8 : 0xf0d7) // fa-caret-up / fa-caret-down
                }
                MouseArea {
                    id: formatMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.toggleFormatList()
                }
            }

            // The dropdown list - scrolls past ~10 rows.
            Rectangle {
                visible: popup.formatOpen
                width: parent.width
                height: Math.min(formatList.contentHeight, 10 * 20) + 6
                radius: 4
                color: Theme.withAlpha(Theme.dimText, 0.08)
                border.width: 1
                border.color: Theme.withAlpha(Theme.dimText, 0.35)

                ListView {
                    id: formatList
                    anchors.fill: parent
                    anchors.margins: 3
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: popup.formatOpen ? popup.formats : []
                    readonly property int cursorRow: popup.formats.findIndex(f => popup.activeKey === "fmt:" + f.key)
                    onCursorRowChanged: if (cursorRow >= 0) positionViewAtIndex(cursorRow, ListView.Contain)
                    Component.onCompleted: positionViewAtIndex(Math.max(0, popup.formats.indexOf(popup.format)), ListView.Contain)

                    delegate: RowFrame {
                        id: fmtRow
                        required property var modelData
                        readonly property bool isCurrent: fmtRow.modelData.key === popup.format?.key
                        width: formatList.width
                        height: 20
                        rowKey: "fmt:" + fmtRow.modelData.key
                        hover: fmtMa.containsMouse

                        Row {
                            x: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Text {
                                text: String.fromCharCode(fmtRow.isCurrent ? 0xf192 : 0xf10c) // fa-dot-circle-o / fa-circle-o
                                color: fmtRow.isCurrent ? Theme.accent : Theme.dimText
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 5
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Label {
                                width: 110
                                text: fmtRow.modelData.width + "×" + fmtRow.modelData.height
                                color: fmtRow.isCurrent ? Theme.text : Theme.dimText
                            }
                            Label {
                                text: fmtRow.modelData.fps + " fps"
                                color: fmtRow.isCurrent ? Theme.text : Theme.dimText
                            }
                        }

                        MouseArea {
                            id: fmtMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popup.pickFormat(fmtRow.modelData)
                        }
                    }
                }
            }

            ToggleRow {
                rowKey: "mirror"
                label: "mirror"
                on: CameraState.mirror
                onToggled: CameraState.mirror = !CameraState.mirror
            }

            Text {
                visible: popup.controls.length === 0
                width: parent.width
                topPadding: 8
                text: CameraState.path ? "reading controls…" : "no camera"
                color: Theme.dimText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 4
            }

            Repeater {
                model: popup.layoutGroups
                delegate: Column {
                    id: sectionCol
                    required property var modelData
                    readonly property var masterControl: popup.controlMap[sectionCol.modelData.master] ?? null
                    readonly property var group: popup.groups[sectionCol.modelData.group] ?? null
                    width: settings.width
                    spacing: 2

                    SectionTitle {
                        text: sectionCol.modelData.title
                    }
                    Repeater {
                        model: sectionCol.modelData.items
                        delegate: ControlRow {}
                    }
                    // What the master's current mode leaves to you.
                    Text {
                        visible: text.length > 0
                        x: 18
                        width: parent.width - 18
                        text: sectionCol.masterControl && sectionCol.group?.caption ? sectionCol.group.caption(sectionCol.masterControl.value) : ""
                        color: Theme.dimText
                        opacity: 0.8
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 5
                        font.italic: true
                        wrapMode: Text.Wrap
                    }
                }
            }

            Item {
                width: 1
                height: 6
            }

            RowFrame {
                visible: popup.controls.length > 0
                rowKey: "reset"
                height: 24
                hover: resetMa.containsMouse
                Label {
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCharCode(0xf0e2) + "   Reset all to defaults" // fa-undo
                }
                MouseArea {
                    id: resetMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: CameraState.resetAll()
                }
            }

            Text {
                visible: CameraState.lastError.length > 0
                width: parent.width
                wrapMode: Text.Wrap
                text: CameraState.lastError
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 5
            }
        }
    }
}
