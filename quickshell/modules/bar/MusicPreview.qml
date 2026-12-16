pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.modules.theme
import qs.modules.overlay

// Expanded "now playing" card, right-click-toggled open from Music.qml.
// Circular art with a glow ring while playing, marquee title, and device
// routing - all sourced natively from Mpris/Pipewire, no external scripts
// (ported/adapted from ilyamiro-quickshell's MusicPopup.qml, which relied
// on playerctl/wpctl/imagemagick polling scripts for the same data we
// already have as live QML properties).
PillPopup {
    id: popup

    cardWidth: card.width
    cardHeight: card.height

    required property MprisPlayer player

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property string deviceIcon: {
        const name = popup.sink?.name ?? "";
        return name.includes("bluez") ? String.fromCharCode(0xf293) // fa-bluetooth
                                       : String.fromCharCode(0xf028); // fa-volume-up
    }
    readonly property string deviceName: {
        const name = popup.sink?.name ?? "";
        const desc = popup.sink?.description ?? "";
        let label;
        if (name.includes("bluez"))
            label = desc.length > 0 ? desc : "Bluetooth";
        else if (name.includes("usb"))
            label = "USB Audio";
        else
            label = desc.length > 0 ? desc : "Speaker";
        return label.length > 20 ? label.slice(0, 20) + "…" : label;
    }

    PwObjectTracker {
        objects: [popup.sink]
    }

    // Not every player reports a usable rate range (many just report
    // 1.0-1.0, meaning "not supported" per the MPRIS convention).
    readonly property bool rateSupported: (popup.player?.minRate ?? 1) < (popup.player?.maxRate ?? 1)
    readonly property string speedIcon: String.fromCharCode(0xf0e4) // fa-tachometer
    readonly property var rateSteps: [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    // Keyboard: h/l seek -/+5s, j/k volume -/+5%, n/p next/prev track,
    // Space play/pause. Volume goes to the player itself when it supports
    // MPRIS volume, else to the default output device.
    property string flash: ""
    Timer {
        id: flashTimer
        interval: 1200
        onTriggered: popup.flash = ""
    }
    function showFlash(text) {
        popup.flash = text;
        flashTimer.restart();
    }

    function nudgeVolume(delta) {
        let v;
        if (popup.player?.volumeSupported) {
            v = Math.max(0, Math.min(1, popup.player.volume + delta));
            popup.player.volume = v;
        } else if (popup.sink?.audio) {
            v = Math.max(0, Math.min(1, popup.sink.audio.volume + delta));
            popup.sink.audio.volume = v;
        } else {
            return;
        }
        popup.showFlash("vol " + Math.round(v * 100) + "%");
    }

    function seek(seconds) {
        if (!(popup.player?.canSeek ?? false))
            return;
        popup.player.position = Math.max(0, Math.min(popup.player.length, popup.player.position + seconds));
    }

    // Seconds as "m:ss", minutes uncapped (a 75-minute mix reads "75:00").
    // Not Format.clock, which switches to h:mm:ss from an hour.
    function minSec(seconds) {
        const s = Math.floor(seconds);
        return "%1:%2".arg(Math.floor(s / 60)).arg(String(s % 60).padStart(2, "0"));
    }

    // Listed under the card while key hints are on (see KeyHelp).
    keyHints: popup.player ? [
        { key: "space", label: "play/pause" },
        { key: "n/p", label: "track" },
        { key: "h/l", label: "seek 5s" },
        { key: "j/k", label: "volume" }
    ] : []

    onVimAction: (name, count) => {
        if (!popup.player)
            return;
        switch (name) {
        case "left":
            popup.seek(-5 * count);
            break;
        case "right":
            popup.seek(5 * count);
            break;
        case "down":
            popup.nudgeVolume(-0.05 * count);
            break;
        case "up":
            popup.nudgeVolume(0.05 * count);
            break;
        case "next":
            if (popup.player.canGoNext)
                popup.player.next();
            break;
        case "prev":
            if (popup.player.canGoPrevious)
                popup.player.previous();
            break;
        case "space":
            if (popup.player.canTogglePlaying)
                popup.player.togglePlaying();
            break;
        }
    }

    function cycleRate() {
        if (!popup.player)
            return;
        const steps = popup.rateSteps.filter(r => r >= popup.player.minRate - 0.001 && r <= popup.player.maxRate + 0.001);
        if (steps.length === 0)
            return;
        const idx = steps.findIndex(r => Math.abs(r - popup.player.rate) < 0.01);
        popup.player.rate = steps[(idx + 1) % steps.length];
    }

    // ---- Floating-only spectrum visualizer ----
    // `cava` in raw mode: one line per frame, `bandCount` values 0..100
    // separated by ';'. Only runs while floating and playing, so a docked
    // popup (or a paused one) costs nothing.
    readonly property int bandCount: 40
    property var bands: []

    Process {
        id: cava
        running: popup.floating && (popup.player?.isPlaying ?? false)
        command: ["bash", "-c", 'exec cava -p <(printf "%s\\n" "[general]" "bars = $0" "framerate = 30" "[input]" "method = pipewire" "source = auto" "[output]" "method = raw" "raw_target = /dev/stdout" "data_format = ascii" "ascii_max_range = 100" "bar_delimiter = 59" "frame_delimiter = 10")', String(popup.bandCount)]
        stdout: SplitParser {
            onRead: line => popup.bands = line.split(";").filter(v => v.length > 0).map(Number)
        }
        onRunningChanged: {
            if (!running)
                popup.bands = [];
        }
    }

    // Keeps position/length-derived bindings (the progress bar) live -
    // Mpris doesn't push position updates on its own.
    Timer {
        interval: 1000
        running: popup.player?.isPlaying ?? false
        repeat: true
        onTriggered: popup.player.positionChanged()
    }

    Item {
        id: card
        width: 380
        height: layout.implicitHeight + 32

        Column {
            id: layout
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 12

            // Mirrored bars around the midline, accent-tinted and brighter
            // toward the peaks; idle bars rest as a thin dotted line.
            Item {
                visible: popup.floating
                width: parent.width
                height: popup.floating ? 120 : 0

                Row {
                    anchors.fill: parent
                    spacing: 3

                    Repeater {
                        model: popup.bandCount

                        Item {
                            id: band
                            required property int index
                            readonly property real level: Math.max(0, Math.min(1, (popup.bands[band.index] ?? 0) / 100))

                            width: (parent.width - (popup.bandCount - 1) * parent.spacing) / popup.bandCount
                            height: parent.height

                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width
                                height: Math.max(2, band.level * parent.height)
                                radius: Math.min(width / 2, 3)
                                color: Theme.withAlpha(Theme.accent, 0.35 + 0.65 * band.level)
                                Behavior on height { NumberAnimation { duration: 60 } }
                            }
                        }
                    }
                }
            }

            Row {
                width: parent.width
                spacing: 14

                // The ring is a plain Rectangle over a borderless clip:
                // ClippingRectangle's own border goes through its mask
                // shader and comes out aliased, uneven, and fringed. The
                // clip is inset 1px so its (also aliased) edge sits under
                // the ring.
                Item {
                    id: artWrap
                    width: 92
                    height: 92
                    anchors.verticalCenter: parent.verticalCenter

                    ClippingRectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: width / 2
                        color: Theme.pillBg

                        Image {
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            source: popup.player?.trackArtUrl ?? ""
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        antialiasing: true
                        border.width: 2
                        border.color: (popup.player?.isPlaying ?? false) ? Theme.accent : Theme.pillBorder
                        Behavior on border.color { ColorAnimation { duration: 400 } }
                    }
                }

                Column {
                    width: parent.width - artWrap.width - 14
                    anchors.verticalCenter: artWrap.verticalCenter
                    spacing: 5

                    // Marquee title - only scrolls if it doesn't fit.
                    Item {
                        id: titleClip
                        width: parent.width
                        height: titleMain.implicitHeight
                        clip: true

                        readonly property int gap: 40
                        readonly property bool overflow: titleMain.implicitWidth > titleClip.width

                        Row {
                            id: titleRow
                            spacing: titleClip.gap

                            Text {
                                id: titleMain
                                text: popup.player?.trackTitle ?? ""
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize + 2
                                font.bold: true

                                onTextChanged: {
                                    titleRow.x = 0;
                                    titleAnim.restart();
                                }
                            }
                            Text {
                                text: titleMain.text
                                visible: titleClip.overflow
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize + 2
                                font.bold: true
                            }
                        }

                        SequentialAnimation {
                            id: titleAnim
                            loops: Animation.Infinite
                            running: titleClip.overflow

                            PauseAnimation { duration: 2000 }
                            NumberAnimation {
                                target: titleRow
                                property: "x"
                                from: 0
                                to: -(titleMain.implicitWidth + titleClip.gap)
                                duration: (titleMain.implicitWidth + titleClip.gap) * 20
                            }
                            PropertyAction { target: titleRow; property: "x"; value: 0 }
                        }
                    }

                    Text {
                        width: parent.width
                        text: popup.player?.trackArtist ?? ""
                        color: Theme.dimText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        elide: Text.ElideRight
                    }

                    Row {
                        spacing: 6
                        Text {
                            text: popup.deviceIcon
                            color: Theme.dimText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 2
                        }
                        Text {
                            text: popup.deviceName
                            color: Theme.dimText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 2
                        }
                        Text {
                            visible: popup.rateSupported
                            text: popup.speedIcon + " " + (popup.player?.rate ?? 1).toFixed(2) + "x"
                            color: speedMa.containsMouse ? Theme.text : Theme.dimText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 2
                            MouseArea {
                                id: speedMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: popup.cycleRate()
                            }
                        }
                        Text {
                            visible: popup.flash.length > 0
                            text: popup.flash
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 2
                        }
                    }
                }
            }

            Rectangle {
                id: progressTrack
                width: parent.width
                height: 5
                radius: 2.5
                color: Theme.dimText

                readonly property real fraction: (popup.player?.length ?? 0) > 0
                    ? (popup.player.position / popup.player.length) : 0
                // While dragging, the bar follows the cursor and the actual
                // seek happens once on release - not one MPRIS seek per pixel.
                readonly property real shownFraction: Math.max(0, Math.min(1,
                    seekArea.pressed ? seekArea.dragFraction : progressTrack.fraction))

                Rectangle {
                    width: parent.width * progressTrack.shownFraction
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent
                }

                // Leading-edge knob, a touch bigger while hovered/dragged.
                Rectangle {
                    id: knob
                    // Not readonly - a Behavior can't animate a readonly property.
                    property real size: seekArea.pressed || seekArea.containsMouse ? 13 : 11
                    x: progressTrack.width * progressTrack.shownFraction - knob.width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: knob.size
                    height: knob.size
                    radius: knob.size / 2
                    color: Theme.accent
                    border.width: 1
                    border.color: Theme.pillBorder
                    Behavior on size { NumberAnimation { duration: 80 } }
                }

                // Hitbox well taller than the 5px track (overlaps only the
                // spacing around it), so it doesn't take a pixel-exact aim.
                MouseArea {
                    id: seekArea
                    property real dragFraction: 0

                    function fractionAt(x) {
                        return Math.max(0, Math.min(1, x / width));
                    }

                    anchors.fill: parent
                    anchors.topMargin: -8
                    anchors.bottomMargin: -8
                    enabled: popup.player?.canSeek ?? false
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    preventStealing: true
                    onPressed: mouse => seekArea.dragFraction = seekArea.fractionAt(mouse.x)
                    onPositionChanged: mouse => {
                        if (pressed)
                            seekArea.dragFraction = seekArea.fractionAt(mouse.x);
                    }
                    onReleased: popup.player.position = seekArea.dragFraction * popup.player.length
                }
            }

            Item {
                width: parent.width
                height: positionLabel.implicitHeight

                Text {
                    id: positionLabel
                    anchors.left: parent.left
                    text: popup.minSec(popup.player?.position ?? 0)
                    color: Theme.dimText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 1
                }
                Text {
                    anchors.right: parent.right
                    text: popup.minSec(popup.player?.length ?? 0)
                    color: Theme.dimText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 1
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 30

                readonly property string iconPrev: String.fromCharCode(0xf048) // fa-step-backward
                readonly property string iconPlay: String.fromCharCode(0xf04b) // fa-play
                readonly property string iconPause: String.fromCharCode(0xf04c) // fa-pause
                readonly property string iconNext: String.fromCharCode(0xf051) // fa-step-forward

                Text {
                    text: parent.iconPrev
                    color: (popup.player?.canGoPrevious ?? false) ? Theme.text : Theme.dimText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize + 5
                    MouseArea {
                        anchors.fill: parent
                        enabled: popup.player?.canGoPrevious ?? false
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.player.previous()
                    }
                }
                Text {
                    text: popup.player?.isPlaying ? parent.iconPause : parent.iconPlay
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize + 5
                    MouseArea {
                        anchors.fill: parent
                        enabled: popup.player?.canTogglePlaying ?? false
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.player.togglePlaying()
                    }
                }
                Text {
                    text: parent.iconNext
                    color: (popup.player?.canGoNext ?? false) ? Theme.text : Theme.dimText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize + 5
                    MouseArea {
                        anchors.fill: parent
                        enabled: popup.player?.canGoNext ?? false
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.player.next()
                    }
                }
            }
        }
    }
}
