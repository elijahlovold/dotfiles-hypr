pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.overlay
import "../common/Format.js" as Format

// Drive/phone popup, opened from Drives.qml. A plain text listing in the
// spirit of the Homelab and Sound popups: one header line per physical disk,
// then one monospace row per filesystem -
//
//   ▸ Samsung SSD 990 PRO           nvme0n1 · 1.8T
//   › ● root    ext4   ━━━━━━━━━━──────  58%  1.1T/1.8T
//     ○ data    btrfs  ┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄    —   not mounted
//   ▸ Phone
//     ● Pixel 8  MTP   mounted
//    ⏎ open  u unmount  e eject                       r refresh
//
// ● mounted, ○ not mounted, ◌ working, ✗ last action failed. Bars are % used
// (thin Rectangles, as in SoundPreview), red from 95%. Floating widens the
// rows to add free space and the mountpoint.
//
// Keys: j/k/gg/G move, Enter opens (mounts if needed, terminal there), u
// unmounts, e ejects the row's disk; on the phone f = Android File Transfer,
// m = mirror (scrcpy). r re-lists. The hint line acts on the cursor row and
// is clickable; hovering a row moves the cursor there, clicking it opens.
// Actions run in DrivesState (scripts/hypr-usb), so they outlive the popup:
// the ones that open a window (open, files, mirror) close it first so the
// new window gets focus, the rest keep it open with their progress / error
// on the status line.
PillPopup {
    id: popup

    cardWidth: card.width
    cardHeight: card.height

    required property var drives
    required property var phones
    required property string phoneMount

    readonly property string status: DrivesState.status
    readonly property bool busy: DrivesState.busy
    readonly property string busyPath: DrivesState.busyPath
    readonly property string errorPath: DrivesState.errorPath

    readonly property var disks: {
        const sorted = popup.drives.filter(d => d.removable).concat(popup.drives.filter(d => !d.removable));
        const out = [], byPath = {};
        for (const d of sorted) {
            if (!byPath[d.disk]) {
                byPath[d.disk] = {
                    path: d.disk,
                    model: d.model,
                    size: d.diskSize,
                    kind: d.kind,
                    removable: d.removable,
                    parts: []
                };
                out.push(byPath[d.disk]);
            }
            byPath[d.disk].parts.push(d);
        }
        return out;
    }
    readonly property var phone: popup.phones.length > 0 ? popup.phones[0] : null
    readonly property bool phoneMounted: popup.phoneMount.length > 0

    // `launches`: the action opens a window - close first (PillPopup.launch).
    function run(args, message, path, launches) {
        if (DrivesState.busy)
            return;
        if (launches)
            popup.close();
        DrivesState.run(args, message, path, launches);
    }

    // Used fraction, or -1 when unmounted / not reported.
    function usedFrac(d) {
        if (d.mountpoint.length === 0 || !(Number(d.fssize) > 0) || d.fsused === null)
            return -1;
        return Math.min(1, Number(d.fsused) / Number(d.fssize));
    }

    function displayName(d) {
        const mp = d.mountpoint === "/" ? "root" : d.mountpoint.split("/").pop();
        return d.label || mp || d.path.replace("/dev/", "");
    }

    // ● mounted, ○ not, ◌ working, ✗ failed.
    function stateGlyph(path, disk, mounted) {
        if (popup.busy && popup.busyPath === path)
            return "◌";
        if (popup.errorPath.length > 0 && (popup.errorPath === path || popup.errorPath === disk))
            return "✗";
        return mounted ? "●" : "○";
    }

    // Fill levels have no event of their own - re-list on open.
    Component.onCompleted: DrivesState.refresh()

    // ── Cursor + actions ─────────────────────────────────────────────────
    // Every selectable row top to bottom, tracked by key so a re-list
    // doesn't move the cursor. Disk headers aren't rows: e on any of a
    // disk's partitions ejects it.
    readonly property var entries: {
        const out = [];
        for (const disk of popup.disks)
            for (const p of disk.parts)
                out.push({ key: p.path, part: p });
        for (const ph of popup.phones)
            out.push({ key: "phone:" + ph.id, phone: ph });
        return out;
    }
    property string cursorKey: ""
    readonly property int cursorIndex: popup.entries.findIndex(e => e.key === popup.cursorKey)
    readonly property var cursorEntry: popup.entries[popup.cursorIndex] ?? null

    function moveCursor(index) {
        if (popup.entries.length > 0)
            popup.cursorKey = popup.entries[Math.max(0, Math.min(popup.entries.length - 1, index))].key;
    }

    onKeyboardActivated: {
        if (popup.cursorIndex < 0)
            popup.moveCursor(0);
    }

    // What the cursor row can do: [{ key, label, run }], in hint order.
    readonly property var actions: {
        const e = popup.cursorEntry;
        if (!e)
            return [];
        if (e.phone) {
            const out = [
                { key: "⏎", label: popup.phoneMounted ? "open" : "mount", run: () => popup.run(["open-phone"], "Mounting phone…", "phone", true) },
                { key: "f", label: "files", run: () => popup.run(["gui-phone"], "Opening Android File Transfer…", "phone", true) },
                { key: "m", label: "mirror", run: () => popup.run(["scrcpy"], "Starting scrcpy…", "phone", true) }
            ];
            if (popup.phoneMounted)
                out.push({ key: "u", label: "unmount", run: () => popup.run(["unmount-phone"], "Unmounting phone…", "phone") });
            return out;
        }
        const p = e.part;
        const out = [{ key: "⏎", label: p.mountpoint.length > 0 ? "open" : "mount", run: () => popup.run(["open", p.path], "Opening " + p.path + "…", p.path, true) }];
        if (p.removable && p.mountpoint.length > 0)
            out.push({ key: "u", label: "unmount", run: () => popup.run(["unmount", p.path], "Unmounting " + p.path + "…", p.path) });
        if (p.removable)
            out.push({ key: "e", label: "eject", run: () => popup.run(["eject", p.disk], "Ejecting " + p.disk + "…", p.disk) });
        return out;
    }

    function trigger(key) {
        const a = popup.actions.find(a => a.key === key);
        if (a)
            a.run();
    }

    onVimAction: (name, count) => {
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
        case "select":
            popup.trigger("⏎");
            break;
        case "key:r":
            DrivesState.refresh();
            break;
        default:
            if (name.startsWith("key:"))
                popup.trigger(name.slice(4));
        }
    }

    // ── Layout ───────────────────────────────────────────────────────────
    TextMetrics {
        id: charMetrics
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 3
        text: "0"
    }
    readonly property real ch: Math.ceil(charMetrics.advanceWidth)
    // Column widths in characters; the bar takes what's left.
    readonly property var cols: popup.floating
        ? { name: 14, fs: 7, pct: 5, size: 12, free: 11, mount: 18 }
        : { name: 11, fs: 6, pct: 5, size: 11, free: 0, mount: 0 }

    component Cell: Text {
        id: cell
        property int chars: 0
        // Fixed column when `chars` is set; otherwise the Text's own width
        // (binding it to implicitWidth loops once elide kicks in).
        Binding on width {
            when: cell.chars > 0
            value: cell.chars * popup.ch
        }
        color: Theme.dimText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 3
        elide: Text.ElideRight
    }

    // Thin used-space bar; dotted line while there's no figure.
    component UsageBar: Item {
        id: bar
        property real frac: -1
        height: 12

        Rectangle {
            visible: bar.frac >= 0
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 4
            radius: 2
            color: Theme.withAlpha(Theme.dimText, 0.35)

            Rectangle {
                width: parent.width * Math.max(0, bar.frac)
                height: parent.height
                radius: parent.radius
                color: bar.frac >= 0.95 ? Theme.error : Theme.accent
            }
        }
        Cell {
            visible: bar.frac < 0
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            clip: true
            elide: Text.ElideNone
            text: "┄".repeat(64)
            opacity: 0.5
        }
    }

    // One selectable line: cursor mark, state glyph, then whatever cells.
    component Line: Rectangle {
        id: line
        required property string rowKey
        property string glyph: ""
        property color glyphColor: Theme.dimText
        default property alias cells: lineCells.data
        signal activated
        readonly property bool isCursor: popup.cursorKey === line.rowKey

        width: parent?.width ?? 0
        height: 20
        radius: 3
        color: line.isCursor ? Theme.hoverBg : "transparent"

        Row {
            id: lineCells
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: popup.ch

            Cell {
                chars: 1
                text: line.isCursor ? "›" : ""
                color: Theme.accent
                font.bold: true
            }
            Cell {
                chars: 1
                text: line.glyph
                color: line.glyphColor
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: popup.cursorKey = line.rowKey
            onClicked: line.activated()
        }
    }

    // Disk / section header.
    component Header: Row {
        property string title: ""
        property string meta: ""
        spacing: popup.ch
        Cell {
            text: "▸"
            color: Theme.dimText
        }
        Cell {
            text: parent.title
            color: Theme.text
            font.bold: true
        }
        Cell {
            text: parent.meta
        }
    }

    Item {
        id: card
        width: popup.floating ? 720 : 400
        height: layout.implicitHeight + 28

        Column {
            id: layout
            x: 14
            y: 14
            width: card.width - 28
            spacing: 2

            // Title line
            Item {
                width: layout.width
                height: titleText.implicitHeight + 6
                Text {
                    id: titleText
                    text: "Storage"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }
                Cell {
                    anchors.right: parent.right
                    anchors.baseline: titleText.baseline
                    text: {
                        const mounted = popup.drives.filter(d => d.mountpoint.length > 0).length;
                        const removable = popup.disks.filter(d => d.removable).length;
                        return mounted + "/" + popup.drives.length + " mounted · "
                               + popup.disks.length + (popup.disks.length === 1 ? " disk" : " disks")
                               + (removable > 0 ? " · " + removable + " removable" : "");
                    }
                }
            }

            Cell {
                visible: popup.drives.length === 0 && popup.phones.length === 0
                text: "  no drives found"
            }

            Repeater {
                model: popup.disks
                delegate: Column {
                    id: diskBlock
                    required property var modelData
                    width: layout.width
                    spacing: 0

                    Item {
                        width: 1
                        height: 4
                    }
                    Header {
                        title: diskBlock.modelData.model || diskBlock.modelData.path.replace("/dev/", "")
                        meta: diskBlock.modelData.path.replace("/dev/", "") + " · " + Format.bytes(diskBlock.modelData.size)
                              + " · " + diskBlock.modelData.kind + (diskBlock.modelData.removable ? " · removable" : "")
                    }

                    Repeater {
                        model: diskBlock.modelData.parts
                        delegate: Line {
                            id: partLine
                            required property var modelData
                            readonly property bool mounted: modelData.mountpoint.length > 0
                            readonly property real frac: popup.usedFrac(modelData)
                            // Fixed cells + cursor/glyph + spacings; the bar gets the rest.
                            readonly property real fixedChars: 2 + popup.cols.name + popup.cols.fs + popup.cols.pct + popup.cols.size
                                                               + popup.cols.free + popup.cols.mount
                                                               + 7 + (popup.cols.free > 0 ? 1 : 0) + (popup.cols.mount > 0 ? 1 : 0)

                            rowKey: modelData.path
                            glyph: popup.stateGlyph(modelData.path, modelData.disk, partLine.mounted)
                            glyphColor: partLine.glyph === "✗" ? Theme.error : partLine.mounted ? Theme.accent : Theme.dimText
                            onActivated: popup.trigger("⏎")

                            Cell {
                                chars: popup.cols.name
                                text: popup.displayName(partLine.modelData)
                                color: partLine.mounted ? Theme.text : Theme.dimText
                            }
                            Cell {
                                chars: popup.cols.fs
                                text: partLine.modelData.fstype
                            }
                            UsageBar {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(popup.ch * 4, partLine.width - partLine.fixedChars * popup.ch)
                                frac: partLine.frac
                            }
                            Cell {
                                chars: popup.cols.pct
                                horizontalAlignment: Text.AlignRight
                                text: partLine.frac >= 0 ? Math.round(partLine.frac * 100) + "%" : "—"
                                color: partLine.frac >= 0.95 ? Theme.error : partLine.frac >= 0 ? Theme.text : Theme.dimText
                            }
                            Cell {
                                chars: popup.cols.size
                                text: partLine.frac >= 0
                                      ? Format.bytes(partLine.modelData.fsused) + "/" + Format.bytes(partLine.modelData.fssize)
                                      : partLine.mounted ? Format.bytes(partLine.modelData.size) : "not mounted"
                            }
                            Cell {
                                visible: popup.cols.free > 0
                                chars: popup.cols.free
                                text: partLine.frac >= 0 ? Format.bytes(partLine.modelData.fsavail) + " free" : Format.bytes(partLine.modelData.size)
                            }
                            Cell {
                                visible: popup.cols.mount > 0
                                chars: popup.cols.mount
                                elide: Text.ElideMiddle
                                text: partLine.mounted ? partLine.modelData.mountpoint : partLine.modelData.path
                            }
                        }
                    }
                }
            }

            // Phone section: always shown floating, only when present docked.
            Column {
                visible: popup.phones.length > 0 || popup.floating
                width: layout.width
                spacing: 0

                Item {
                    width: 1
                    height: 4
                }
                Header {
                    title: "Phone"
                    meta: popup.phone ? "MTP" + (popup.phoneMounted ? " · " + popup.phoneMount : "") : ""
                }
                Cell {
                    visible: popup.phones.length === 0
                    text: "    none · plug in and pick File transfer"
                }
                Repeater {
                    model: popup.phones
                    delegate: Line {
                        id: phoneLine
                        required property var modelData
                        rowKey: "phone:" + modelData.id
                        glyph: popup.stateGlyph("phone", "", popup.phoneMounted)
                        glyphColor: phoneLine.glyph === "✗" ? Theme.error : popup.phoneMounted ? Theme.accent : Theme.dimText
                        onActivated: popup.trigger("⏎")

                        Cell {
                            chars: popup.cols.name + popup.cols.fs + 1
                            text: phoneLine.modelData.name || "Phone"
                            color: Theme.text
                        }
                        Cell {
                            text: popup.phoneMounted ? "mounted" : "connected"
                        }
                    }
                }
            }

            Item {
                width: 1
                height: 6
            }

            // Running / last failed action.
            Cell {
                visible: popup.status.length > 0
                width: layout.width
                text: (popup.busy ? "◌ " : "✗ ") + popup.status
                color: popup.busy ? Theme.dimText : Theme.error
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }

            // The cursor row's keys.
            Item {
                width: layout.width
                height: hintRow.height

                Row {
                    id: hintRow
                    spacing: popup.ch * 2

                    Cell {
                        visible: popup.actions.length === 0
                        text: "j/k move"
                    }
                    Repeater {
                        model: popup.actions
                        delegate: Text {
                            id: hint
                            required property var modelData
                            textFormat: Text.StyledText
                            text: "<font color=\"" + Theme.accent + "\">" + modelData.key + "</font> " + modelData.label
                            color: hintMa.containsMouse ? Theme.text : Theme.dimText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 3
                            MouseArea {
                                id: hintMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: hint.modelData.run()
                            }
                        }
                    }
                }

                Text {
                    id: refreshHint
                    anchors.right: parent.right
                    textFormat: Text.StyledText
                    text: "<font color=\"" + Theme.accent + "\">r</font> refresh"
                    color: refreshMa.containsMouse ? Theme.text : Theme.dimText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 3
                    MouseArea {
                        id: refreshMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DrivesState.refresh()
                    }
                }
            }
        }
    }
}
