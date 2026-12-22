import QtQuick

// Month grid, weeks starting on Monday. Wheel or arrows change month, a click on the title returns.
Item {
    id: c
    required property date today
    property int shift: 0
    readonly property date first: new Date(today.getFullYear(), today.getMonth() + shift, 1)
    readonly property int lead: (first.getDay() + 6) % 7
    readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
    readonly property real cell: width / 7
    implicitHeight: 34 + 22 + Math.ceil((lead + days) / 7) * 32
    WheelHandler { onWheel: event => c.shift += event.angleDelta.y < 0 ? 1 : -1 }
    MouseArea {
        width: name.implicitWidth; height: 30
        onClicked: c.shift = 0
        Text { id: name; anchors.verticalCenter: parent.verticalCenter; text: c.first.toLocaleDateString(Qt.locale("en_GB"), "MMMM yyyy"); color: Verre.ink; font.family: Verre.face; font.pixelSize: 16; font.capitalization: Font.Capitalize }
    }
    Row {
        anchors.right: parent.right; spacing: 6
        Pill { size: 28; icon: "chevron_left"; onClicked: c.shift-- }
        Pill { size: 28; icon: "chevron_right"; onClicked: c.shift++ }
    }
    Repeater {
        model: ["M", "T", "W", "T", "F", "S", "S"]
        delegate: Text {
            required property string modelData
            required property int index
            x: index * c.cell; y: 34; width: c.cell; horizontalAlignment: Text.AlignHCenter
            text: modelData; color: Verre.mute; font.family: Verre.face; font.pixelSize: 11
        }
    }
    // Days slide in from the side of the month they come from.
    onShiftChanged: { slide.from = (shift > was ? 1 : -1) * 36; was = shift; slide.restart() }
    property int was: 0
    property real drift: 0
    NumberAnimation { id: slide; target: c; property: "drift"; to: 0; duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial }
    Repeater {
        model: c.days
        delegate: Item {
            opacity: 1 - Math.min(1, Math.abs(c.drift) / 36)
            required property int index
            readonly property int at: c.lead + index
            readonly property bool now: c.shift === 0 && index + 1 === c.today.getDate()
            x: at % 7 * c.cell + c.drift; y: 56 + Math.floor(at / 7) * 32
            width: c.cell; height: 32
            Rectangle { anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: Verre.accent; visible: parent.now }
            Text {
                anchors.centerIn: parent
                text: parent.index + 1
                color: parent.now ? Verre.surface : parent.at % 7 > 4 ? Verre.mute : Verre.ink
                font.family: Verre.face; font.pixelSize: 13
            }
        }
    }
}
