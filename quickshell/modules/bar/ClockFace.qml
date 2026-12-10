pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.modules.theme
import "../common/Format.js" as Format

// One of seven clock designs, drawn for the epoch-ms time in `now` (the owner
// drives it, e.g. ClockPreview's FrameAnimation - nothing here ticks on its
// own). Faces that don't spell the time out in digits get a HH:mm:ss.zzz
// readout under them, so every design shows millisecond time.
//
// Ordered roughly plain -> digital -> sci-fi -> abstract. Everything is
// Rectangles, Text and QtQuick.Shapes (no Canvas), so redrawing every frame
// stays on the GPU. Colours come from Theme.
Item {
    id: face

    // Design by name (see `designs`); an unknown name shows the first.
    property string design: ""
    property real now: Date.now()

    // The designs, in n/p order - the one list of them (ClockState and
    // ClockConfig refer to them by name).
    readonly property var designs: [
        { name: "Wall", readout: true, face: wallFace },
        { name: "Flip", readout: false, face: flipFace },
        { name: "Seven-segment", readout: false, face: segFace },
        { name: "Tape", readout: true, face: tapeFace },
        { name: "HUD", readout: false, face: hudFace },
        { name: "Binary", readout: true, face: binaryFace },
        { name: "Orbital", readout: true, face: orbitalFace }
    ]
    readonly property int index: Math.max(0, face.designs.findIndex(d => d.name === face.design))
    readonly property bool showReadout: face.designs[face.index].readout

    readonly property real faceW: 300
    readonly property real faceH: 220
    // Every design takes the same slot (face + readout strip), so switching
    // designs never resizes the popup; readout-less faces centre in it.
    readonly property real readoutH: 36
    readonly property real slotH: face.faceH + face.readoutH

    implicitWidth: face.faceW
    implicitHeight: face.slotH
    width: implicitWidth
    height: implicitHeight

    // ── Time ─────────────────────────────────────────────────────────────
    readonly property var t: new Date(face.now)
    readonly property int hours: face.t.getHours()
    readonly property int minutes: face.t.getMinutes()
    readonly property int seconds: face.t.getSeconds()
    readonly property int millis: face.t.getMilliseconds()
    readonly property real secF: face.seconds + face.millis / 1000
    readonly property real minF: face.minutes + face.secF / 60
    readonly property real hourF: face.hours % 12 + face.minF / 60
    readonly property real dayF: face.hours + face.minF / 60

    // Date parts change once a day (or with the UTC offset), not per frame:
    // they hang off ints, which only notify when their value changes.
    readonly property int tzOffset: -face.t.getTimezoneOffset() // minutes east of UTC
    readonly property int dayKey: Math.floor((face.now + face.tzOffset * 60000) / 86400000)
    // Local noon of today (noon so a DST hour either way stays on the day).
    readonly property var day: new Date(face.dayKey * 86400000 + 43200000 - face.tzOffset * 60000)

    function pad3(n) {
        return String(n).padStart(3, "0");
    }
    readonly property string stamp: Format.pad2(face.hours) + ":" + Format.pad2(face.minutes) + ":" + Format.pad2(face.seconds) + "." + face.pad3(face.millis)

    // ── Palette ──────────────────────────────────────────────────────────
    readonly property color ink: Theme.text
    readonly property color dim: Theme.dimText
    readonly property color accent: Theme.accent
    readonly property color faint: Theme.withAlpha(Theme.text, 0.1)
    readonly property color panel: Theme.withAlpha(Theme.color0, 0.7)
    readonly property string mono: Theme.fontFamily

    function polar(cx, cy, r, deg) {
        const a = deg * Math.PI / 180;
        return Qt.point(cx + r * Math.sin(a), cy - r * Math.cos(a));
    }

    Loader {
        id: faceLoader
        y: face.showReadout ? 0 : face.readoutH / 2
        width: face.faceW
        height: face.faceH
        sourceComponent: face.designs[face.index].face
    }

    Row {
        id: readoutRow
        visible: face.showReadout
        anchors.horizontalCenter: parent.horizontalCenter
        y: face.faceH + 4
        Text {
            text: Format.pad2(face.hours) + ":" + Format.pad2(face.minutes) + ":" + Format.pad2(face.seconds)
            color: face.ink
            font.family: face.mono
            font.pixelSize: 22
            font.bold: true
        }
        Text {
            text: "." + face.pad3(face.millis)
            color: face.accent
            font.family: face.mono
            font.pixelSize: 22
        }
    }

    // ── Shared pieces ────────────────────────────────────────────────────

    // A hand pivoting on its parent's centre; `tail` pokes out behind it.
    component Hand: Rectangle {
        id: hand
        property real angle: 0
        property real length: 50
        property real tail: 0
        width: 4
        height: hand.length + hand.tail
        radius: hand.width / 2
        antialiasing: true
        x: (parent?.width ?? 0) / 2 - hand.width / 2
        y: (parent?.height ?? 0) / 2 - hand.length
        transform: Rotation {
            origin.x: hand.width / 2
            origin.y: hand.length
            angle: hand.angle
        }
    }

    // Arc around its parent's centre; angles clockwise from 12 o'clock.
    component Arc: Shape {
        id: arc
        property real radius: 50
        property real start: 0
        property real sweep: 90
        property real stroke: 3
        property color color: "white"
        property int cap: ShapePath.FlatCap
        property int strokeStyle: ShapePath.SolidLine
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: arc.sweep > 0.05
        ShapePath {
            strokeColor: arc.color
            strokeWidth: arc.stroke
            fillColor: "transparent"
            capStyle: arc.cap
            strokeStyle: arc.strokeStyle
            dashPattern: [2, 3]
            PathAngleArc {
                centerX: arc.width / 2
                centerY: arc.height / 2
                radiusX: arc.radius
                radiusY: arc.radius
                startAngle: arc.start - 90
                sweepAngle: Math.min(arc.sweep, 359.99)
            }
        }
    }

    // Circle centred on (cx, cy).
    component Dot: Rectangle {
        id: dot
        property real cx: 0
        property real cy: 0
        property real size: 6
        width: dot.size
        height: dot.size
        radius: dot.size / 2
        x: dot.cx - dot.size / 2
        y: dot.cy - dot.size / 2
        antialiasing: true
    }

    // Half of a split-flap card: the top or bottom half of a full-height
    // card face, clipped.
    component CardHalf: Item {
        id: half
        property string text: ""
        property bool upper: true
        property real cardH: 84
        property real angle: 0
        clip: true
        width: parent?.width ?? 0
        height: half.cardH / 2
        y: half.upper ? 0 : half.cardH / 2
        transform: Rotation {
            axis { x: 1; y: 0; z: 0 }
            origin.x: half.width / 2
            origin.y: half.upper ? half.height : 0
            angle: half.angle
        }
        Rectangle {
            width: half.width
            height: half.cardH
            y: half.upper ? 0 : -half.cardH / 2
            radius: 6
            color: Theme.lighten(Theme.color0, 0.07)
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, 0.08)
            Text {
                anchors.centerIn: parent
                text: half.text
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: half.cardH * 0.56
                font.bold: true
            }
        }
    }

    // A two-digit split-flap card that flips when `value` changes.
    component FlipCard: Item {
        id: card
        property string value: "00"
        property string cur: ""
        property string prev: ""
        property real p: 1
        width: 80
        height: 88
        Component.onCompleted: {
            card.cur = card.value;
            card.prev = card.value;
        }
        onValueChanged: {
            if (card.cur === card.value)
                return;
            card.prev = card.cur;
            card.cur = card.value;
            flipAnim.restart();
        }
        NumberAnimation {
            id: flipAnim
            target: card
            property: "p"
            from: 0
            to: 1
            duration: 300
            easing.type: Easing.InQuad
        }
        // New value's top behind, old value's bottom until the flap lands.
        CardHalf { text: card.cur; cardH: card.height }
        CardHalf { text: card.p >= 1 ? card.cur : card.prev; upper: false; cardH: card.height }
        // The flap: old top folds down to edge-on, then new bottom unfolds.
        CardHalf {
            visible: card.p < 0.5
            text: card.prev
            cardH: card.height
            angle: -card.p * 180
        }
        CardHalf {
            visible: card.p >= 0.5 && card.p < 1
            text: card.cur
            upper: false
            cardH: card.height
            angle: (1 - card.p) * 180
        }
        Rectangle {
            width: parent.width
            height: 2
            y: parent.height / 2 - 1
            color: Theme.withAlpha(Theme.color0, 0.9)
        }
    }

    // A seven-segment digit (-1 = blank), drawn slightly italic.
    component SevenSeg: Item {
        id: seg
        property int digit: 8
        property real thick: 5
        property color on: "white"
        property color off: "#20ffffff"
        readonly property var masks: ["1111110", "0110000", "1101101", "1111001", "0110011", "1011011", "1011111", "1110000", "1111111", "1111011"]
        readonly property string mask: seg.digit >= 0 ? seg.masks[seg.digit] : "0000000"
        width: 26
        height: 52
        transform: Matrix4x4 {
            matrix: Qt.matrix4x4(1, -0.08, 0, seg.height * 0.04, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
        }
        Repeater {
            // a b c d e f g: [horizontal, x, y] in units of the box.
            model: [[true, 0, 0], [false, 1, 0], [false, 1, 1], [true, 0, 2], [false, 0, 1], [false, 0, 0], [true, 0, 1]]
            Rectangle {
                id: s
                required property var modelData
                required property int index
                readonly property real g: 1
                readonly property real t: seg.thick
                readonly property real vh: seg.height / 2 - s.t / 2 - 2 * s.g
                width: s.modelData[0] ? seg.width - s.t - 2 * s.g : s.t
                height: s.modelData[0] ? s.t : s.vh
                x: s.modelData[0] ? s.t / 2 + s.g : s.modelData[1] * (seg.width - s.t)
                y: s.modelData[0] ? s.modelData[2] * (seg.height - s.t) / 2 : s.t / 2 + s.g + s.modelData[2] * (seg.height / 2 - s.t / 2)
                radius: s.t / 2
                antialiasing: true
                color: seg.mask[s.index] === "1" ? seg.on : seg.off
            }
        }
    }

    // A horizontally scrolling scale with a fixed centre index.
    component Tape: Item {
        id: tape
        property real value: 0
        property int modulo: 60
        property real spacing: 46
        property int subdiv: 5
        property int digits: 2
        property string prefix: ""
        property color ink: "white"
        property color dim: "gray"
        property color accent: "red"
        readonly property int span: Math.ceil(tape.width / tape.spacing / 2) + 1
        width: 280
        height: 38
        clip: true
        Rectangle {
            anchors.fill: parent
            radius: 4
            color: Theme.withAlpha(Theme.text, 0.05)
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, 0.08)
        }
        Repeater {
            model: tape.span * 2 + 1
            Item {
                id: mark
                required property int index
                readonly property int k: Math.floor(tape.value) - tape.span + mark.index
                readonly property real dist: Math.abs(mark.x - tape.width / 2) / (tape.width / 2)
                x: tape.width / 2 + (mark.k - tape.value) * tape.spacing
                width: tape.spacing
                height: tape.height
                Rectangle {
                    width: 1.5
                    height: 9
                    x: -0.75
                    color: tape.ink
                    opacity: 1 - mark.dist * 0.8
                }
                Repeater {
                    model: tape.subdiv - 1
                    Rectangle {
                        required property int index
                        width: 1
                        height: 5
                        x: (index + 1) * tape.spacing / tape.subdiv - 0.5
                        color: tape.dim
                    }
                }
                Text {
                    x: -width / 2
                    y: 11
                    text: tape.prefix + String(((mark.k % tape.modulo) + tape.modulo) % tape.modulo).padStart(tape.digits, "0")
                    color: tape.ink
                    opacity: Math.max(0.12, 1 - mark.dist * 1.1)
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    font.bold: mark.dist < 0.1
                }
            }
        }
        Rectangle {
            x: tape.width / 2 - 1
            width: 2
            height: tape.height
            color: tape.accent
        }
    }

    // ── 1. Wall ──────────────────────────────────────────────────────────
    Component {
        id: wallFace
        Item {
            id: wall
            readonly property real r: 104
            Rectangle {
                anchors.centerIn: parent
                width: 2 * wall.r
                height: width
                radius: width / 2
                color: face.panel
                border.width: 3
                border.color: face.ink
            }
            Repeater {
                model: 60
                Rectangle {
                    id: tick
                    required property int index
                    readonly property bool major: tick.index % 5 === 0
                    width: tick.major ? 3 : 1.5
                    height: tick.major ? 11 : 5
                    color: tick.major ? face.ink : face.dim
                    antialiasing: true
                    x: wall.width / 2 - tick.width / 2
                    y: wall.height / 2 - wall.r + 7
                    transform: Rotation {
                        origin.x: tick.width / 2
                        origin.y: wall.r - 7
                        angle: tick.index * 6
                    }
                }
            }
            Repeater {
                model: 12
                Text {
                    id: num
                    required property int index
                    readonly property point p: face.polar(wall.width / 2, wall.height / 2, wall.r - 30, num.index * 30)
                    text: num.index === 0 ? 12 : num.index
                    x: num.p.x - width / 2
                    y: num.p.y - height / 2
                    color: face.ink
                    font.family: face.mono
                    font.pixelSize: 17
                    font.bold: num.index % 3 === 0
                }
            }
            Hand { angle: face.hourF * 30; length: 54; tail: 10; width: 7; color: face.ink }
            Hand { angle: face.minF * 6; length: 80; tail: 12; width: 4.5; color: face.ink }
            Hand { angle: face.secF * 6; length: 90; tail: 22; width: 2; color: face.accent }
            Dot { cx: wall.width / 2; cy: wall.height / 2; size: 10; color: face.accent }
        }
    }

    // ── 2. Flip ──────────────────────────────────────────────────────────
    Component {
        id: flipFace
        Item {
            id: flip
            Row {
                id: cards
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -14
                spacing: 6
                FlipCard { value: Format.pad2(face.hours) }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 16
                    Dot { size: 7; x: 0; y: 0; color: face.dim }
                    Dot { size: 7; x: 0; y: 0; color: face.dim }
                }
                FlipCard { value: Format.pad2(face.minutes) }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 16
                    Dot { size: 7; x: 0; y: 0; color: face.dim }
                    Dot { size: 7; x: 0; y: 0; color: face.dim }
                }
                FlipCard { value: Format.pad2(face.seconds) }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: cards.bottom
                anchors.topMargin: 12
                width: msText.width + 20
                height: msText.height + 6
                radius: 4
                color: Theme.lighten(Theme.color0, 0.07)
                Text {
                    id: msText
                    anchors.centerIn: parent
                    text: "." + face.pad3(face.millis)
                    color: face.accent
                    font.family: face.mono
                    font.pixelSize: 22
                    font.bold: true
                }
            }
        }
    }

    // ── 3. Seven-segment ─────────────────────────────────────────────────
    Component {
        id: segFace
        Item {
            id: lcd
            readonly property color on: face.accent
            readonly property color off: Theme.withAlpha(face.accent, 0.08)
            Rectangle {
                anchors.centerIn: parent
                width: 296
                height: 140
                radius: 10
                color: Theme.withAlpha(Theme.color0, 0.85)
                border.width: 1
                border.color: Theme.withAlpha(face.accent, 0.3)
            }
            Row {
                id: days
                anchors.horizontalCenter: parent.horizontalCenter
                y: lcd.height / 2 - 58
                spacing: 9
                Repeater {
                    model: ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
                    Text {
                        required property string modelData
                        required property int index
                        text: modelData
                        color: index === face.day.getDay() ? lcd.on : lcd.off
                        font.family: face.mono
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: days.y + 24
                spacing: 4
                SevenSeg { digit: Math.floor(face.hours / 10); on: lcd.on; off: lcd.off }
                SevenSeg { digit: face.hours % 10; on: lcd.on; off: lcd.off }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14
                    Rectangle { width: 5; height: 5; radius: 1; color: face.millis < 500 ? lcd.on : lcd.off }
                    Rectangle { width: 5; height: 5; radius: 1; color: face.millis < 500 ? lcd.on : lcd.off }
                }
                SevenSeg { digit: Math.floor(face.minutes / 10); on: lcd.on; off: lcd.off }
                SevenSeg { digit: face.minutes % 10; on: lcd.on; off: lcd.off }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14
                    Rectangle { width: 5; height: 5; radius: 1; color: face.millis < 500 ? lcd.on : lcd.off }
                    Rectangle { width: 5; height: 5; radius: 1; color: face.millis < 500 ? lcd.on : lcd.off }
                }
                SevenSeg { digit: Math.floor(face.seconds / 10); on: lcd.on; off: lcd.off }
                SevenSeg { digit: face.seconds % 10; on: lcd.on; off: lcd.off }
                Item {
                    width: 18
                    height: 52
                    Row {
                        anchors.bottom: parent.bottom
                        spacing: 3
                        Rectangle { width: 4; height: 4; radius: 1; color: lcd.on; anchors.bottom: parent.bottom }
                        SevenSeg { digit: Math.floor(face.millis / 100); width: 14; height: 28; thick: 3; on: lcd.on; off: lcd.off }
                    }
                }
                SevenSeg { digit: Math.floor(face.millis / 10) % 10; width: 14; height: 28; thick: 3; on: lcd.on; off: lcd.off; anchors.bottom: parent.bottom }
                SevenSeg { digit: face.millis % 10; width: 14; height: 28; thick: 3; on: lcd.on; off: lcd.off; anchors.bottom: parent.bottom }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: lcd.height / 2 + 46
                text: "24H  ·  " + Qt.formatDate(face.day, "dd MMM yyyy").toUpperCase()
                color: Theme.withAlpha(face.accent, 0.6)
                font.family: face.mono
                font.pixelSize: 10
                font.bold: true
            }
        }
    }

    // ── 4. Tape ──────────────────────────────────────────────────────────
    Component {
        id: tapeFace
        Item {
            Column {
                anchors.centerIn: parent
                spacing: 6
                Row {
                    spacing: 8
                    Text { width: 28; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: "HRS"; color: face.accent; font.family: face.mono; font.pixelSize: 10 }
                    Tape { width: 250; value: face.dayF; modulo: 24; subdiv: 4; ink: face.ink; dim: face.dim; accent: face.accent }
                }
                Row {
                    spacing: 8
                    Text { width: 28; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: "MIN"; color: face.accent; font.family: face.mono; font.pixelSize: 10 }
                    Tape { width: 250; value: face.minF; modulo: 60; ink: face.ink; dim: face.dim; accent: face.accent }
                }
                Row {
                    spacing: 8
                    Text { width: 28; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: "SEC"; color: face.accent; font.family: face.mono; font.pixelSize: 10 }
                    Tape { width: 250; value: face.secF; modulo: 60; subdiv: 10; ink: face.ink; dim: face.dim; accent: face.accent }
                }
                Row {
                    spacing: 8
                    Text { width: 28; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: "1/10"; color: face.accent; font.family: face.mono; font.pixelSize: 10 }
                    Tape { width: 250; value: face.secF * 10; modulo: 10; spacing: 40; digits: 1; prefix: "."; subdiv: 10; ink: face.ink; dim: face.dim; accent: face.accent }
                }
            }
        }
    }

    // ── 5. HUD ───────────────────────────────────────────────────────────
    Component {
        id: hudFace
        Item {
            id: hud
            readonly property real cx: hud.width / 2
            readonly property real cy: hud.height / 2
            HudCornerBrackets {
                markColor: Theme.withAlpha(face.accent, 0.8)
                bracketLen: 14
            }
            Item {
                anchors.centerIn: parent
                width: 220
                height: 220
                // Slow counter-rotating dashed rim
                // (fixed arc, turned as a whole: rotating the Shape is
                // cheaper than rebuilding its path every frame)
                Arc { radius: 106; rotation: -face.secF * 6; sweep: 300; stroke: 1; color: face.dim; strokeStyle: ShapePath.DashLine }
                // 24 hour segments
                Repeater {
                    model: 24
                    Arc {
                        required property int index
                        radius: 98
                        start: index * 15 + 1.5
                        sweep: 12
                        stroke: 5
                        color: index < face.hours ? Theme.withAlpha(face.accent, 0.85) : index === face.hours ? face.ink : face.faint
                    }
                }
                Arc { radius: 86; sweep: 360; stroke: 2; color: face.faint }
                Arc { radius: 86; sweep: face.minF * 6; stroke: 2; color: face.ink }
                // Seconds tick ring
                Repeater {
                    model: 60
                    Rectangle {
                        id: stick
                        required property int index
                        width: 2
                        height: stick.index % 5 === 0 ? 8 : 5
                        x: 110 - 1
                        y: 110 - 78
                        antialiasing: true
                        color: stick.index === face.seconds ? face.ink : stick.index < face.seconds ? face.accent : face.faint
                        transform: Rotation { origin.x: 1; origin.y: 78; angle: stick.index * 6 }
                    }
                }
                // Millisecond sweep + scanner
                Arc { radius: 64; sweep: face.millis * 0.36; stroke: 2; color: face.accent }
                Arc { radius: 60; rotation: face.millis * 0.36 - 40; sweep: 40; stroke: 6; color: Theme.withAlpha(face.accent, 0.18) }
                Column {
                    anchors.centerIn: parent
                    spacing: -2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "CHRONO"
                        color: face.dim
                        font.family: face.mono
                        font.pixelSize: 9
                        font.letterSpacing: 2
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Format.pad2(face.hours) + ":" + Format.pad2(face.minutes)
                        color: face.ink
                        font.family: face.mono
                        font.pixelSize: 30
                        font.bold: true
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Format.pad2(face.seconds) + "." + face.pad3(face.millis)
                        color: face.accent
                        font.family: face.mono
                        font.pixelSize: 15
                    }
                }
            }
            Column {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text { text: "UTC"; color: face.dim; font.family: face.mono; font.pixelSize: 9 }
                Text {
                    readonly property int off: face.tzOffset
                    text: (off >= 0 ? "+" : "-") + Format.pad2(Math.floor(Math.abs(off) / 60)) + Format.pad2(Math.abs(off) % 60)
                    color: face.ink
                    font.family: face.mono
                    font.pixelSize: 11
                }
            }
            Column {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text { anchors.right: parent.right; text: "DOY"; color: face.dim; font.family: face.mono; font.pixelSize: 9 }
                Text {
                    anchors.right: parent.right
                    text: face.pad3(Math.floor((face.day - new Date(face.day.getFullYear(), 0, 0)) / 86400000))
                    color: face.ink
                    font.family: face.mono
                    font.pixelSize: 11
                }
            }
        }
    }

    // ── 6. Binary (BCD) ──────────────────────────────────────────────────
    Component {
        id: binaryFace
        Item {
            id: bin
            readonly property var cols: [
                { v: Math.floor(face.hours / 10), bits: 2 },
                { v: face.hours % 10, bits: 4 },
                { v: Math.floor(face.minutes / 10), bits: 3 },
                { v: face.minutes % 10, bits: 4 },
                { v: Math.floor(face.seconds / 10), bits: 3 },
                { v: face.seconds % 10, bits: 4 }
            ]
            Row {
                id: grid
                anchors.horizontalCenter: parent.horizontalCenter
                y: 10
                spacing: 10
                Column {
                    spacing: 8
                    Repeater {
                        model: [8, 4, 2, 1]
                        Text {
                            required property int modelData
                            height: 24
                            verticalAlignment: Text.AlignVCenter
                            text: modelData
                            color: face.dim
                            font.family: face.mono
                            font.pixelSize: 10
                        }
                    }
                }
                Repeater {
                    model: 6
                    Column {
                        id: col
                        required property int index
                        readonly property var c: bin.cols[col.index]
                        spacing: 8
                        // Gap between the HH / MM / SS pairs.
                        leftPadding: col.index % 2 === 0 && col.index > 0 ? 10 : 0
                        Repeater {
                            model: 4
                            Rectangle {
                                id: led
                                required property int index
                                readonly property int bit: 3 - led.index
                                readonly property bool lit: (col.c.v >> led.bit) & 1
                                width: 24
                                height: 24
                                radius: 12
                                opacity: led.bit < col.c.bits ? 1 : 0
                                color: led.lit ? face.accent : face.faint
                                border.width: led.lit ? 3 : 0
                                border.color: Theme.withAlpha(face.ink, 0.35)
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: col.c.v
                            color: face.ink
                            font.family: face.mono
                            font.pixelSize: 11
                        }
                    }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: grid.bottom
                anchors.topMargin: 10
                spacing: 4
                Text { text: "ms"; color: face.dim; font.family: face.mono; font.pixelSize: 10; anchors.verticalCenter: parent.verticalCenter }
                Repeater {
                    model: 10
                    Rectangle {
                        required property int index
                        readonly property bool lit: (face.millis >> (9 - index)) & 1
                        width: 14
                        height: 14
                        radius: 3
                        color: lit ? face.accent : face.faint
                    }
                }
            }
        }
    }

    // ── 7. Orbital ──────────────────────────────────────────────────────
    Component {
        id: orbitalFace
        Item {
            id: orb
            readonly property real cx: orb.width / 2
            readonly property real cy: orb.height / 2
            readonly property point hp: face.polar(orb.cx, orb.cy, 94, face.hourF * 30)
            readonly property point mp: face.polar(orb.cx, orb.cy, 66, face.minF * 6)
            readonly property point sp: face.polar(orb.cx, orb.cy, 40, face.secF * 6)
            readonly property point moon: face.polar(orb.sp.x, orb.sp.y, 11, face.millis * 0.36)
            // Fixed starfield (deterministic LCG).
            Repeater {
                model: 70
                Rectangle {
                    required property int index
                    readonly property real r1: (Math.sin(index * 12.9898) * 43758.5453) % 1
                    readonly property real r2: (Math.sin(index * 78.233 + 1.7) * 24634.6345) % 1
                    x: Math.abs(r1) * orb.width
                    y: Math.abs(r2) * orb.height
                    width: index % 7 === 0 ? 2 : 1
                    height: width
                    color: face.ink
                    opacity: 0.15 + (index % 5) * 0.08
                }
            }
            Arc { radius: 94; sweep: 360; stroke: 1; color: face.faint }
            Arc { radius: 66; sweep: 360; stroke: 1; color: face.faint }
            Arc { radius: 40; sweep: 360; stroke: 1; color: face.faint }
            Arc { radius: 94; sweep: face.hourF * 30; stroke: 2; color: Theme.withAlpha(Theme.color6, 0.5) }
            Arc { radius: 66; sweep: face.minF * 6; stroke: 2; color: Theme.withAlpha(face.accent, 0.5) }
            Arc { radius: 40; sweep: face.secF * 6; stroke: 2; color: Theme.withAlpha(Theme.color14, 0.5) }
            Dot { cx: orb.cx; cy: orb.cy; size: 40; color: Theme.withAlpha(face.accent, 0.12) }
            Dot { cx: orb.cx; cy: orb.cy; size: 28; color: Theme.withAlpha(face.accent, 0.25) }
            Dot { cx: orb.cx; cy: orb.cy; size: 18; color: face.accent }
            Dot { cx: orb.hp.x; cy: orb.hp.y; size: 18; color: Theme.color6; border.width: 2; border.color: Theme.withAlpha(face.ink, 0.3) }
            Dot { cx: orb.mp.x; cy: orb.mp.y; size: 12; color: face.accent }
            Dot { cx: orb.sp.x; cy: orb.sp.y; size: 8; color: Theme.color14 }
            Dot { cx: orb.moon.x; cy: orb.moon.y; size: 4; color: face.ink }
        }
    }
}
