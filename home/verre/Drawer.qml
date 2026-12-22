import QtQuick

// A panel that grows out of the frame. It draws nothing itself: Blob.qml merges its rectangle
// (bx, by, bw, bh) with the frame, so it swells out of the edge and fuses with its neighbours.
Item {
    id: d
    required property string edge          // top | bottom | left | right
    property bool open: false
    property real start: -1                // offset along the edge in px; -1 = centred
    property real length: 560              // size along the edge
    property real depth: 320               // size away from the edge
    // Both in the units of the content; on screen they are k times that.
    property real k: Verre.scaleFor(parent?.height ?? 1080)
    readonly property real fullLen: length * k
    readonly property real fullDep: depth * k
    property real round: 30
    property real pin: .5                  // side that stays put while it widens: 0 start, 1 end
    // Drawers sharing a host turn into one another on the same edge instead of closing and opening.
    property var host: null
    default property alias content: body.data
    readonly property bool hovered: hover.hovered

    readonly property bool vertical: edge === "left" || edge === "right"
    property real reveal: 0
    property var from: null                // geometry taken over from the previous drawer
    property real morph: 1
    function mix(a, b) { return a + (b - a) * morph }
    readonly property real middle: start >= 0 ? start + fullLen / 2 : (vertical ? parent.height : parent.width) / 2
    readonly property real len: from ? mix(from.len, fullLen) : fullLen
    readonly property real dep: from ? mix(from.dep, fullDep) : fullDep
    readonly property real mid: from ? mix(from.mid, middle) : middle
    // Starts one fillet behind the edge: there the merge adds nothing, so the frame swells
    // smoothly from flat.
    readonly property real shown: (dep + Verre.fillet) * reveal - Verre.fillet
    readonly property real out: Math.max(0, shown)
    // Leaves the edge as a narrow round drop, then spreads into a panel.
    readonly property real wide: len * (from ? 1 : .5 + .5 * reveal)
    readonly property real centre: mid + (pin - .5) * (len - wide)
    readonly property real tip: round + (from ? 0 : Math.max(0, 1 - reveal) * 90)
    readonly property bool live: reveal > .001
    visible: live

    onOpenChanged: open ? show() : hide()
    Component.onCompleted: if (open) show()
    function show() {
        const o = host?.current, pulled = host?.pulled
        if (host) { host.current = d; host.pulled = null }
        slide.stop()
        if (pulled?.edge === edge) {
            from = pulled
            reveal = 1; morph = 0
            morphing.restart()
            return
        }
        if (o && o !== d && o.edge === edge && o.reveal > .4) {
            from = { len: o.len, dep: o.dep, mid: o.mid }
            o.drop()
            reveal = 1; morph = 0
            morphing.restart()
            return
        }
        from = null; morph = 1
        slide.to = 1; slide.duration = Verre.ms(560); slide.easing.bezierCurve = Verre.spatial
        slide.start()
    }
    function hide() {
        if (!live) return
        slide.stop()
        slide.to = 0; slide.duration = Verre.ms(300); slide.easing.bezierCurve = Verre.accel
        slide.start()
    }
    function drop() { slide.stop(); morphing.stop(); reveal = 0 }
    NumberAnimation { id: slide; target: d; property: "reveal"; easing.type: Easing.BezierSpline }
    NumberAnimation {
        id: morphing
        target: d; property: "morph"; from: 0; to: 1
        duration: Verre.ms(480); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial
        onFinished: d.from = null
    }

    property real frame: Verre.frame
    x: edge === "left" ? frame : edge === "right" ? parent.width - frame - out : centre - wide / 2
    y: edge === "top" ? frame : edge === "bottom" ? parent.height - frame - out : centre - wide / 2
    width: vertical ? out : wide
    height: vertical ? wide : out

    // The rectangle runs far past the screen edge, so its outer corners never show.
    readonly property real far: 200
    readonly property real bx: edge === "left" ? -far : edge === "right" ? parent.width - frame - shown : centre - wide / 2
    readonly property real by: edge === "top" ? -far : edge === "bottom" ? parent.height - frame - shown : centre - wide / 2
    readonly property real bw: vertical ? far + frame + shown : wide
    readonly property real bh: vertical ? wide : far + frame + shown

    HoverHandler { id: hover }
    // Clicks on the panel itself must not reach the close-on-click-outside layer.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    Item {
        anchors.fill: parent
        clip: true
        Item {
            // Content stays pinned to the tip, so it slides out of the frame.
            width: d.vertical ? d.fullDep : d.fullLen
            height: d.vertical ? d.fullLen : d.fullDep
            x: d.edge === "left" ? d.shown - d.fullDep : d.vertical ? 0 : (d.wide - d.fullLen) / 2
            y: d.edge === "top" ? d.shown - d.fullDep : d.vertical ? (d.wide - d.fullLen) / 2 : 0
            // Comes forward a little as the drawer fills.
            scale: .94 + .06 * Math.min(1, d.reveal)
            transformOrigin: d.edge === "top" ? Item.Top : d.edge === "bottom" ? Item.Bottom : d.edge === "left" ? Item.Left : Item.Right
            opacity: Math.min(1, d.reveal * 1.8) * Math.max(0, Math.min(1, d.morph * 2 - .4))
            Item {
                id: body
                width: d.vertical ? d.depth : d.length
                height: d.vertical ? d.length : d.depth
                scale: d.k; transformOrigin: Item.TopLeft
            }
        }
    }
}
