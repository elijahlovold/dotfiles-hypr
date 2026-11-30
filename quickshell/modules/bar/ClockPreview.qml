pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.theme
import qs.modules.overlay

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
    readonly property var t: new Date(popup.now)
    readonly property int count: ClockState.names.length
    readonly property int design: Math.max(0, Math.min(popup.count - 1, ClockState.design))

    FrameAnimation {
        running: popup.visible
        onTriggered: popup.now = Date.now()
    }

    function pick(i) {
        ClockState.design = ((i % popup.count) + popup.count) % popup.count;
    }

    // First `y` of a `yy`; any other key cancels it.
    property bool yankPending: false

    onVimAction: (name, count) => {
        const yank = name === "key:y";
        if (yank && popup.yankPending)
            popup.copy(face.stamp);
        popup.yankPending = yank && !popup.yankPending;
        if (name === "next")
            popup.pick(popup.design + count);
        else if (name === "prev")
            popup.pick(popup.design - count);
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

    function pad(n, w) {
        return String(n).padStart(w ?? 2, "0");
    }

    // ISO-8601 week number.
    function isoWeek(d) {
        const x = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        x.setUTCDate(x.getUTCDate() + 4 - (x.getUTCDay() || 7));
        return Math.ceil(((x - Date.UTC(x.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7);
    }

    readonly property string utcOffset: {
        const off = -popup.t.getTimezoneOffset();
        return "UTC" + (off >= 0 ? "+" : "-") + popup.pad(Math.floor(Math.abs(off) / 60)) + ":" + popup.pad(Math.abs(off) % 60);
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
                design: popup.design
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
                text: Qt.formatDate(popup.t, "dddd, d MMMM yyyy") + "  ·  W" + popup.isoWeek(popup.t) + "  ·  " + popup.utcOffset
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
