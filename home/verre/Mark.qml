import QtQuick
import QtQuick.Shapes

// One drawn mark, in window coordinates: {tool, color, width, points: [Qt.point]}.
Shape {
    id: mark
    required property var s
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    readonly property string tool: s ? s.tool : ""
    readonly property var pts: s ? s.points : []
    readonly property point a: pts.length ? pts[0] : Qt.point(0, 0)
    readonly property point b: pts.length ? pts[pts.length - 1] : Qt.point(0, 0)
    readonly property real w: s ? s.width : 0
    readonly property color ink: s ? s.color : "transparent"
    // Arrow head: a filled triangle at b, pointing away from a.
    readonly property real len: Math.hypot(b.x - a.x, b.y - a.y) || 1
    readonly property real ux: (b.x - a.x) / len
    readonly property real uy: (b.y - a.y) / len
    readonly property real head: Math.min(len, 10 + w * 3.2)
    function wing(side) {
        const t = Math.PI / 7 * side
        return Qt.point(b.x - head * (ux * Math.cos(t) - uy * Math.sin(t)), b.y - head * (uy * Math.cos(t) + ux * Math.sin(t)))
    }
    ShapePath {
        strokeColor: mark.tool === "rect" || mark.tool === "circle" ? "transparent" : mark.ink
        strokeWidth: mark.w; fillColor: "transparent"
        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
        PathPolyline {
            path: mark.tool === "arrow" ? [mark.a, Qt.point(mark.b.x - mark.ux * mark.head * .6, mark.b.y - mark.uy * mark.head * .6)] : mark.pts
        }
    }
    ShapePath {
        strokeColor: mark.tool === "arrow" ? mark.ink : "transparent"
        fillColor: mark.tool === "arrow" ? mark.ink : "transparent"
        strokeWidth: mark.w * .6; joinStyle: ShapePath.RoundJoin
        PathPolyline { path: mark.tool === "arrow" ? [mark.wing(1), mark.b, mark.wing(-1), mark.wing(1)] : [] }
    }
    ShapePath {
        strokeColor: mark.tool === "rect" ? mark.ink : "transparent"
        strokeWidth: mark.w; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin
        PathRectangle {
            x: Math.min(mark.a.x, mark.b.x); y: Math.min(mark.a.y, mark.b.y)
            width: Math.abs(mark.b.x - mark.a.x); height: Math.abs(mark.b.y - mark.a.y)
            radius: 6
        }
    }
    ShapePath {
        strokeColor: mark.tool === "circle" ? mark.ink : "transparent"
        strokeWidth: mark.w; fillColor: "transparent"
        PathAngleArc {
            centerX: (mark.a.x + mark.b.x) / 2; centerY: (mark.a.y + mark.b.y) / 2
            radiusX: Math.abs(mark.b.x - mark.a.x) / 2; radiusY: Math.abs(mark.b.y - mark.a.y) / 2
            startAngle: 0; sweepAngle: 360
        }
    }
}
