import QtQuick

// Right drawer under the clock: notification history, do-not-disturb, clear all.
Item {
    id: h
    property bool active: false
    anchors.fill: parent
    onActiveChanged: if (active) forceActiveFocus()
    Keys.onEscapePressed: Verre.stage = ""

    Item {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
        height: 40
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Notifications"
            color: Verre.ink; font.family: Verre.face; font.pixelSize: 20
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Repeater {
                model: [
                    { icon: Verre.cfg.dnd ? "notifications_off" : "notifications_active", on: Verre.cfg.dnd, go: () => Verre.cfg.dnd = !Verre.cfg.dnd },
                    { icon: "clear_all", on: false, go: () => Verre.clearAll() }
                ]
                delegate: MouseArea {
                    required property var modelData
                    width: 40; height: 40
                    hoverEnabled: true
                    onClicked: modelData.go()
                    Rectangle {
                        anchors.fill: parent; radius: 20
                        color: parent.modelData.on ? Verre.accent : parent.containsMouse ? Qt.alpha(Verre.accent, .18) : Verre.raised
                    }
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData.icon
                        font.family: Verre.icons; font.pixelSize: 22
                        color: parent.modelData.on ? Verre.surface : Verre.accent
                    }
                }
            }
        }
    }
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 20; topMargin: 14 }
        clip: true
        spacing: 8
        model: h.active ? Verre.history.slice().reverse() : []
        delegate: NotifCard { required property var modelData; n: modelData; width: list.width }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Verre.ms(220) } }
        displaced: Transition { NumberAnimation { property: "y"; duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: Verre.cfg.dnd ? "Ne pas déranger · rien de nouveau" : "Rien de nouveau"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }
}
