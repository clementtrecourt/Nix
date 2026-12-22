import QtQuick

// Small button: a label, an icon, or both. `on` fills it with the accent.
MouseArea {
    id: p
    property string text: ""
    property string icon: ""
    property bool on: false
    property real size: 34
    width: Math.max(size, row.implicitWidth + (text ? 26 : 0)); height: size
    hoverEnabled: true
    opacity: enabled ? 1 : .35
    scale: pressed ? .93 : 1
    Behavior on scale { NumberAnimation { duration: Verre.ms(p.pressed ? 90 : 380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
    Rectangle {
        anchors.fill: parent; radius: height / 2
        color: p.on ? Verre.accent : p.containsMouse ? Qt.alpha(Verre.accent, .18) : Verre.raised
        Behavior on color { ColorAnimation { duration: Verre.ms(160) } }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: p.icon; font.family: Verre.icons; font.pixelSize: p.size * .55
            color: p.on ? Verre.surface : Verre.accent
        }
        Text {
            visible: text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: p.text; font.family: Verre.face; font.pixelSize: 13
            color: p.on ? Verre.surface : Verre.ink
        }
    }
}
