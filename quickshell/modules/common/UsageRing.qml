import QtQuick
import QtQuick.Shapes
import qs.modules.theme

// Usage / progress ring: a full track (optionally dashed) with the used
// fraction swept over it clockwise from 12 o'clock. Children are centred
// inside (a % label, a glyph).
//
//   UsageRing {
//       width: 44
//       height: 44
//       fraction: used / total
//   }
Item {
    id: ring

    property real fraction: 0
    property color color: Theme.accent
    property color trackColor: Theme.withAlpha(Theme.foreground, 0.12)
    property real thickness: 4
    property bool dashed: false
    // Drawn sweep never goes below this (a dot at 0 rather than nothing).
    property real minFraction: 0
    // Hide the arc entirely at 0 (or below, "no figure").
    property bool hideEmpty: false
    // Ease fraction changes.
    property bool animated: false
    default property alias content: ringInner.data

    implicitWidth: 44
    implicitHeight: 44

    Behavior on fraction {
        enabled: ring.animated
        NumberAnimation {
            duration: 400
            easing.type: Easing.OutCubic
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: ring.trackColor
            strokeWidth: ring.thickness
            fillColor: "transparent"
            strokeStyle: ring.dashed ? ShapePath.DashLine : ShapePath.SolidLine
            dashPattern: [1.2, 1.4]
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: (ring.width - ring.thickness) / 2
                radiusY: radiusX
                startAngle: 0
                sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: ring.hideEmpty && ring.fraction <= 0 ? "transparent" : ring.color
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: (ring.width - ring.thickness) / 2
                radiusY: radiusX
                startAngle: -90
                sweepAngle: 360 * Math.max(ring.minFraction, Math.min(1, ring.fraction))
            }
        }
    }

    Item {
        id: ringInner
        anchors.fill: parent
    }
}
