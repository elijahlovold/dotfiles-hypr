pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.modules.theme

// The orb around the cursor while dictating (Dictate.qml). Fills one
// screen's OverlayHost; drawn only while the cursor is on that screen.
//
//   listening   accent ring with a soft breathing glow, ripples going out
//               and a slow orbiting arc - the mic is open
//   processing  ring tightens, arc spins fast, tint shifts to foreground
//   done        ring flares outward and fades
//   empty       fades quietly (a tap, or nothing was said)
//   error       red flash, then fades
Item {
    id: root

    required property ShellScreen screen

    readonly property string phase: Dictate.phase
    readonly property point local: Qt.point(Dictate.pos.x - root.screen.x, Dictate.pos.y - root.screen.y)
    readonly property bool here: root.local.x >= 0 && root.local.x < root.screen.width && root.local.y >= 0 && root.local.y < root.screen.height
    readonly property bool busy: Dictate.active && root.here

    Item {
        id: orb

        readonly property bool listening: root.phase === "listening"
        readonly property bool processing: root.phase === "processing"
        readonly property bool ending: ["done", "empty", "error"].includes(root.phase)

        // Driven by `frames`: seconds of animation, ripple cycle 0..1,
        // arc angle in degrees.
        property real t: 0
        property real cycle: 0
        property real angle: 0

        property real ringRadius: {
            switch (root.phase) {
            case "listening":
                return 30;
            case "processing":
                return 20;
            case "done":
                return 56;
            case "error":
                return 38;
            default:
                return 12;
            }
        }
        Behavior on ringRadius {
            NumberAnimation {
                duration: orb.ending ? Dictate.outroMs : 240
                easing.type: Easing.OutCubic
            }
        }

        property color tint: root.phase === "error" ? Theme.error : orb.processing ? Theme.foreground : Theme.accent
        Behavior on tint {
            ColorAnimation {
                duration: 200
            }
        }

        // Degrees per second.
        property real spin: orb.processing ? 540 : 120
        Behavior on spin {
            NumberAnimation {
                duration: 300
            }
        }

        readonly property real breath: orb.listening ? 0.5 + 0.5 * Math.sin(orb.t * 2 * Math.PI / 1.6) : 0

        x: root.local.x
        y: root.local.y
        visible: root.busy
        opacity: orb.listening || orb.processing ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: orb.ending ? (root.phase === "empty" ? 250 : Dictate.outroMs) : 140
                easing.type: Easing.InQuad
            }
        }

        FrameAnimation {
            id: frames
            running: orb.visible
            onTriggered: {
                orb.t += frames.frameTime;
                if (orb.listening)
                    orb.cycle = (orb.cycle + frames.frameTime / 1.4) % 1;
                orb.angle = (orb.angle + frames.frameTime * orb.spin) % 360;
            }
        }

        // Soft glow behind the ring.
        Rectangle {
            readonly property real r: orb.ringRadius + 10 + 6 * orb.breath
            x: -r
            y: -r
            width: 2 * r
            height: 2 * r
            radius: r
            color: Theme.withAlpha(orb.tint, 0.10 + 0.08 * orb.breath)
        }

        // Ripples spreading out while the mic is open.
        Repeater {
            model: 2

            Rectangle {
                id: ripple
                required property int index
                readonly property real k: (orb.cycle + ripple.index * 0.5) % 1
                readonly property real r: orb.ringRadius + 34 * ripple.k
                x: -r
                y: -r
                width: 2 * r
                height: 2 * r
                radius: r
                color: "transparent"
                border.width: 1.5
                border.color: orb.tint
                opacity: orb.listening ? 0.55 * (1 - ripple.k) * (1 - ripple.k) : 0
            }
        }

        // The ring: dark halo under it keeps it readable on bright windows.
        Rectangle {
            readonly property real r: orb.ringRadius + 1.5
            x: -r
            y: -r
            width: 2 * r
            height: 2 * r
            radius: r
            color: "transparent"
            border.width: 5
            border.color: Theme.withAlpha(Theme.background, 0.45)
        }
        Rectangle {
            readonly property real r: orb.ringRadius
            x: -r
            y: -r
            width: 2 * r
            height: 2 * r
            radius: r
            color: "transparent"
            border.width: 2
            border.color: orb.tint
        }

        // Orbiting arc just outside the ring.
        Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: orb.tint
                strokeWidth: 2.5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    radiusX: orb.ringRadius + 7
                    radiusY: orb.ringRadius + 7
                    startAngle: orb.angle
                    sweepAngle: orb.processing ? 110 : 70
                }
            }
            ShapePath {
                strokeColor: Theme.withAlpha(orb.tint, 0.5)
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    radiusX: orb.ringRadius + 7
                    radiusY: orb.ringRadius + 7
                    startAngle: orb.angle + 180
                    sweepAngle: orb.processing ? 110 : 30
                }
            }
        }
    }
}
