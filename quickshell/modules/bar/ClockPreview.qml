pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.theme
import qs.modules.overlay
import "../common/Format.js" as Format

// Clock popup, opened from Clock.qml (hover/right-click docked, left-click
// floating). Shows the current time to the millisecond on the ClockFace
// design in ClockState (starts on ClockConfig.defaultDesign); floating is
// the same card, just bigger.
//
// `now` is refreshed once per rendered frame (FrameAnimation), so the
// readout and sweeping hands advance with the display rather than on a
// timer, and nothing runs while the popup is closed (it's destroyed then).
//
// Keys: n/p next/previous design, yy copies the time (HH:mm:ss.zzz).
// Clicking the clock copies its time
// (HH:mm:ss.zzz at the moment of the click), clicking the unix line copies
// the epoch milliseconds.
PillPopup {
    id: popup

    cardWidth: card.width
    cardHeight: card.height
    floatZoom: 2.2

    property real now: Date.now()

    FrameAnimation {
        running: popup.visible
        onTriggered: popup.now = Date.now()
    }

    // Design `i` in ClockFace.designs order, wrapping around.
    function pick(i) {
        const n = face.designs.length;
        ClockState.design = face.designs[((i % n) + n) % n].name;
    }

    // First `y` of a `yy`; any other key cancels it.
    property bool yankPending: false

    // Listed under the card while key hints are on (see KeyHelp).
    keyHints: [{ key: "n/p", label: "design" }, { key: "yy", label: "copy time" }]

    onVimAction: (name, count) => {
        const yank = name === "key:y";
        if (yank && popup.yankPending)
            popup.copy(face.stamp);
        popup.yankPending = yank && !popup.yankPending;
        if (name === "next")
            popup.pick(face.index + count);
        else if (name === "prev")
            popup.pick(face.index - count);
    }

    // What was last copied, shown briefly in place of the unix line.
    property string copied: ""

    function copy(text) {
        Quickshell.execDetached(["wl-copy", text]);
        popup.copied = text;
        copiedTimer.restart();
    }

    Timer {
        id: copiedTimer
        interval: 1200
        onTriggered: popup.copied = ""
    }

    // ISO-8601 week number.
    function isoWeek(d) {
        const x = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        x.setUTCDate(x.getUTCDate() + 4 - (x.getUTCDay() || 7));
        return Math.ceil(((x - Date.UTC(x.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7);
    }

    // Off the face's day/offset, which only change once a day (or with the
    // zone), so the date line isn't rebuilt every frame.
    readonly property string utcOffset: {
        const off = face.tzOffset;
        return "UTC" + (off >= 0 ? "+" : "-") + Format.pad2(Math.floor(Math.abs(off) / 60)) + ":" + Format.pad2(Math.abs(off) % 60);
    }

    Item {
        id: card
        width: content.width + 32
        height: content.height + 28

        Column {
            id: content
            x: 16
            y: 14
            spacing: 10

            ClockFace {
                id: face
                design: ClockState.design
                now: popup.now

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.copy(face.stamp)
                }
            }

            Text {
                width: face.width
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDate(face.day, "dddd, d MMMM yyyy") + "  ·  W" + popup.isoWeek(face.day) + "  ·  " + popup.utcOffset
                color: Theme.dimText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 4
            }

            Text {
                width: face.width
                horizontalAlignment: Text.AlignHCenter
                text: popup.copied.length > 0 ? "copied " + popup.copied : "unix " + Math.floor(popup.now)
                color: popup.copied.length > 0 ? Theme.accent : unixMouse.containsMouse ? Theme.text : Theme.dimText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 4

                MouseArea {
                    id: unixMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.copy(String(Math.floor(popup.now)))
                }
            }
        }
    }
}
