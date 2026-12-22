import QtQuick

// Seek bar of the music drawer (shaders/squiggle.frag): ripples while playing, flattens on pause.
MouseArea {
    id: q
    property real value: 0
    property bool playing: false
    property bool shown: false
    signal moved(real to)
    height: 26
    function ask(px) { moved(Math.max(0, Math.min(1, px / width))) }
    onPressed: event => { Verre.dragging = true; ask(event.x) }
    onReleased: Verre.dragging = false
    onCanceled: Verre.dragging = false
    onPositionChanged: event => { if (pressed) ask(event.x) }
    ShaderEffect {
        anchors.fill: parent
        property color accent: Verre.accent
        property color rest: Qt.alpha(Verre.ink, .16)
        property size full: Qt.size(width, height)
        property real value: Math.max(0, Math.min(1, q.value))
        property real phase: 0
        NumberAnimation on phase { running: q.shown && q.playing; from: 0; to: 2 * Math.PI; duration: 1300; loops: Animation.Infinite }
        property real amp: q.playing && !q.pressed ? 3.4 : 0
        Behavior on amp { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.OutCubic } }
        fragmentShader: Qt.resolvedUrl("shaders/squiggle.frag.qsb")
    }
}
