import QtQuick

// Slider: press, drag or wheel. Shows `value`; the owner applies what `moved` asks for.
MouseArea {
    id: b
    property real value: 0
    property real step: .02
    signal moved(real to)
    height: 22
    hoverEnabled: true
    function ask(px) { moved(Math.max(0, Math.min(1, px / width))) }
    onPressed: event => { Verre.dragging = true; ask(event.x) }
    onReleased: Verre.dragging = false
    onCanceled: Verre.dragging = false
    onPositionChanged: event => { if (pressed) ask(event.x) }
    onWheel: event => moved(Math.max(0, Math.min(1, value + Math.sign(event.angleDelta.y) * step)))
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: b.pressed ? 9 : 6; radius: height / 2
        Behavior on height { NumberAnimation { duration: Verre.ms(220); easing.type: Easing.OutCubic } }
        color: Qt.alpha(Verre.ink, .12)
        Rectangle { width: Math.max(height, parent.width * Math.min(1, b.value)); height: parent.height; radius: height / 2; color: Verre.accent }
    }
    Rectangle {
        x: (parent.width - width) * Math.min(1, b.value)
        anchors.verticalCenter: parent.verticalCenter
        width: b.pressed ? 20 : b.containsMouse ? 17 : 14; height: width; radius: width / 2
        Behavior on width { NumberAnimation { duration: Verre.ms(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
        color: Verre.ink
    }
}
