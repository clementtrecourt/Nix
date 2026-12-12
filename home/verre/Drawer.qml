import QtQuick
import QtQuick.Shapes

// A panel that grows out of the frame: same black, concave fillets where it meets the
// border, so frame and panel read as one piece of material.
Item {
    id: d
    required property string edge          // top | bottom | left | right
    property bool open: false
    property real along: .5                // centre position along the edge, 0..1
    property real start: -1                // or a fixed offset along the edge, in px
    property real length: 560              // content size along the edge
    property real depth: 320               // content size away from the edge
    property real fillet: 26
    property real round: 30
    default property alias content: body.data

    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property int frame: Verre.cfg.edge
    property real reveal: open ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: Verre.ms(d.open ? 560 : 260)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: d.open ? Verre.spatial : Verre.accel
        }
    }
    readonly property real shown: Math.max(0, depth * reveal)
    readonly property real span: length + 2 * fillet
    visible: reveal > .002

    width: vertical ? shown : span
    height: vertical ? span : shown
    x: edge === "left" ? frame - 1 : edge === "right" ? parent.width - frame - shown + 1 : start >= 0 ? start : (parent.width - span) * along
    y: edge === "top" ? frame - 1 : edge === "bottom" ? parent.height - frame - shown + 1 : start >= 0 ? start : (parent.height - span) * along

    // Path drawn in (u along edge, v away from edge), then mapped to the item.
    readonly property real fe: Math.min(fillet, shown / 2)
    readonly property real re: Math.min(round, shown / 2, length / 2)
    readonly property bool mirrored: edge === "bottom" || edge === "left"
    function px(u, v) { return edge === "top" || edge === "bottom" ? u : edge === "left" ? v : shown - v }
    function py(u, v) { return edge === "top" ? v : edge === "bottom" ? shown - v : u }
    readonly property int inward: mirrored ? PathArc.Counterclockwise : PathArc.Clockwise
    readonly property int outward: mirrored ? PathArc.Clockwise : PathArc.Counterclockwise

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Verre.surface
            strokeWidth: 0
            strokeColor: "transparent"
            startX: d.px(d.fillet - d.fe, 0); startY: d.py(d.fillet - d.fe, 0)
            PathArc { x: d.px(d.fillet, d.fe); y: d.py(d.fillet, d.fe); radiusX: d.fe; radiusY: d.fe; direction: d.inward }
            PathLine { x: d.px(d.fillet, d.shown - d.re); y: d.py(d.fillet, d.shown - d.re) }
            PathArc { x: d.px(d.fillet + d.re, d.shown); y: d.py(d.fillet + d.re, d.shown); radiusX: d.re; radiusY: d.re; direction: d.outward }
            PathLine { x: d.px(d.fillet + d.length - d.re, d.shown); y: d.py(d.fillet + d.length - d.re, d.shown) }
            PathArc { x: d.px(d.fillet + d.length, d.shown - d.re); y: d.py(d.fillet + d.length, d.shown - d.re); radiusX: d.re; radiusY: d.re; direction: d.outward }
            PathLine { x: d.px(d.fillet + d.length, d.fe); y: d.py(d.fillet + d.length, d.fe) }
            PathArc { x: d.px(d.fillet + d.length + d.fe, 0); y: d.py(d.fillet + d.length + d.fe, 0); radiusX: d.fe; radiusY: d.fe; direction: d.inward }
        }
    }

    // Clicks on the panel itself must not reach the close-on-click-outside layer.
    MouseArea { anchors.fill: parent }

    Item {
        anchors.fill: parent
        anchors.leftMargin: d.vertical ? 0 : d.fillet
        anchors.rightMargin: d.vertical ? 0 : d.fillet
        anchors.topMargin: d.vertical ? d.fillet : 0
        anchors.bottomMargin: d.vertical ? d.fillet : 0
        clip: true
        Item {
            id: body
            // Content stays pinned to the tip, so it slides out of the frame.
            width: d.vertical ? d.depth : d.length
            height: d.vertical ? d.length : d.depth
            x: d.edge === "left" ? d.shown - d.depth : 0
            y: d.edge === "top" ? d.shown - d.depth : 0
            opacity: Math.min(1, d.reveal * 1.8)
        }
    }
}
