import QtQuick

// Draws the frame and every visible drawer as one shape (shaders/blob.frag). Four bands around
// the edge, grown to what the drawers reach: the empty middle of the screen is never shaded.
Item {
    id: b
    required property var drawers
    property real edge
    property real radius
    property real progress: 0
    property real comet: -1
    property real line: 0
    property vector4d pulse: Qt.vector4d(0, 0, 0, 0)
    property color glow: Verre.accent
    property vector4d bead: Qt.vector4d(0, 0, 0, 0)
    // Glass pulled out of the frame by hand: from (x, y) on the edge to (z, w).
    property vector4d pull: Qt.vector4d(0, 0, 0, 0)
    property real taut: 0                  // 0 = none, else how far, in px
    property string pullSide: ""
    property var beads: []                 // Bead.qml items
    property var bulge: ({})               // side -> px its beads need
    property var waves: []
    property real rain: 0
    property real seed: 0
    function dot(i) { const d = beads[i]; return d && d.size > .5 ? Qt.vector4d(d.cx, d.cy, d.size, d.light) : Qt.vector4d(0, 0, 0, 0) }
    function wave(i) { return waves[i] ?? Qt.vector4d(0, 0, 0, 0) }
    property real slosh: 0                 // the frame leaning sideways when the workspace changes
    anchors.fill: parent

    // The shader takes eight at once; the panel never shows more than five.
    readonly property var live: drawers.filter(d => d.live).slice(0, 8)
    function slot(i) { const d = live[i]; return d ? Qt.vector4d(d.bx, d.by, d.bw, d.bh) : Qt.vector4d(0, 0, 0, 0) }
    function reach(side, limit) {
        return Math.min(limit, Math.ceil(live.filter(d => d.edge === side)
            .reduce((most, d) => Math.max(most, edge + d.shown + 36), edge + Math.max(radius + Math.abs(slosh), waves.length ? 58 : 0, rain > 0 && side === "top" ? 44 : 0, bulge[side] ?? 0, bead.z > 0 ? 60 : 0, taut > 0 && side === pullSide ? taut + 70 : 0) + 2)))
    }
    readonly property real bandTop: reach("top", height)
    readonly property real bandBottom: reach("bottom", height - bandTop)
    readonly property real bandLeft: reach("left", width)
    readonly property real bandRight: reach("right", width - bandLeft)

    Repeater {
        model: 4
        delegate: ShaderEffect {
            required property int index
            x: index === 3 ? b.width - b.bandRight : 0
            y: index === 0 ? 0 : index === 1 ? b.height - b.bandBottom : b.bandTop
            width: index < 2 ? b.width : index === 2 ? b.bandLeft : b.bandRight
            height: index === 0 ? b.bandTop : index === 1 ? b.bandBottom : b.height - b.bandTop - b.bandBottom
            property vector4d area: Qt.vector4d(x, y, width, height)
            property vector4d r0: b.slot(0)
            property vector4d r1: b.slot(1)
            property vector4d r2: b.slot(2)
            property vector4d r3: b.slot(3)
            property vector4d r4: b.slot(4)
            property vector4d r5: b.slot(5)
            property vector4d r6: b.slot(6)
            property vector4d r7: b.slot(7)
            property vector4d ra: Qt.vector4d(b.live[0]?.tip ?? 0, b.live[1]?.tip ?? 0, b.live[2]?.tip ?? 0, b.live[3]?.tip ?? 0)
            property vector4d rb: Qt.vector4d(b.live[4]?.tip ?? 0, b.live[5]?.tip ?? 0, b.live[6]?.tip ?? 0, b.live[7]?.tip ?? 0)
            property color surface: Verre.surface
            property color accent: b.glow
            property vector4d pulse: b.pulse
            property vector4d drop: b.bead
            property vector4d pull: b.pull
            property real taut: b.taut
            property real slosh: b.slosh
            property real rain: b.rain
            property real seed: b.seed
            property vector4d b0: b.dot(0)
            property vector4d b1: b.dot(1)
            property vector4d b2: b.dot(2)
            property vector4d b3: b.dot(3)
            property vector4d b4: b.dot(4)
            property vector4d b5: b.dot(5)
            property vector4d b6: b.dot(6)
            property vector4d b7: b.dot(7)
            property vector4d b8: b.dot(8)
            property vector4d b9: b.dot(9)
            property vector4d w0: b.wave(0)
            property vector4d w1: b.wave(1)
            property vector4d w2: b.wave(2)
            property vector4d w3: b.wave(3)
            property vector2d sun: Verre.sun
            property real gleam: Verre.cfg.gleam
            property size full: Qt.size(b.width, b.height)
            property real edge: b.edge
            property real radius: b.radius
            property real fillet: Verre.fillet
            property real dpr: Screen.devicePixelRatio
            property real progress: b.progress
            property real comet: b.comet
            property real line: b.line
            fragmentShader: Qt.resolvedUrl("shaders/blob.frag.qsb")
        }
    }
}
