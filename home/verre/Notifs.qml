import QtQuick
import Quickshell

// Right drawer under the clock: calendar, timer, then the notification history.
Item {
    id: h
    property bool active: false
    anchors.fill: parent
    // Grows with the history instead of keeping an empty hall open.
    readonly property real wanted: head.y + head.height + 14 + (list.count ? Math.min(420, list.contentHeight) : 54) + 18
    onActiveChanged: if (active) forceActiveFocus()
    Keys.onEscapePressed: Verre.stage = ""

    SystemClock { id: clock; precision: SystemClock.Minutes }
    Text {
        id: hour
        anchors { left: parent.left; top: parent.top; leftMargin: 26; topMargin: 16 }
        text: Qt.formatTime(clock.date, "HH:mm")
        color: Verre.accent; font.family: Verre.face; font.pixelSize: 62; font.weight: Font.Light; font.letterSpacing: -2
    }
    Text {
        anchors { right: parent.right; rightMargin: 26; baseline: hour.baseline }
        horizontalAlignment: Text.AlignRight
        text: clock.date.toLocaleDateString(Qt.locale("en_GB"), "dddd") + "\n" + clock.date.toLocaleDateString(Qt.locale("en_GB"), "d MMMM")
        color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
    }
    Calendar {
        id: month
        anchors { left: parent.left; right: parent.right; top: hour.bottom; margins: 26; topMargin: 18 }
        height: implicitHeight
        today: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())
    }
    Item {
        id: timer
        anchors { left: parent.left; right: parent.right; top: month.bottom; margins: 26; topMargin: 18 }
        height: 40
        // Running: a bar that drains, with the time left in it.
        Rectangle {
            anchors.fill: parent; radius: 20; color: Verre.raised; visible: Verre.timing; clip: true
            Rectangle {
                height: parent.height; radius: 20; color: Qt.alpha(Verre.accent, .24)
                width: Math.max(40, parent.width * (Verre.cfg.timerSpan > 0 ? Verre.timerLeft / Verre.cfg.timerSpan : 0))
                Behavior on width { NumberAnimation { duration: 900 } }
            }
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "timer"; font.family: Verre.icons; font.pixelSize: 20; color: Verre.accent }
            Text {
                x: 44; anchors.verticalCenter: parent.verticalCenter
                text: { const t = Math.ceil(Verre.timerLeft / 1000), h = Math.floor(t / 3600); return (h ? h + ":" + String(Math.floor(t / 60) % 60).padStart(2, "0") : Math.floor(t / 60)) + ":" + String(t % 60).padStart(2, "0") }
                color: Verre.ink; font.family: Verre.face; font.pixelSize: 18; font.features: ({ tnum: 1 })
            }
            Row {
                anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                spacing: 5
                Pill { size: 30; text: "+5"; onClicked: { Verre.cfg.timerEnd += 300000; Verre.cfg.timerSpan += 300000; Verre.tick() } }
                Pill { size: 30; icon: "close"; onClicked: Verre.stopTimer() }
            }
        }
        Row {
            visible: !Verre.timing
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Text { anchors.verticalCenter: parent.verticalCenter; text: "timer"; font.family: Verre.icons; font.pixelSize: 21; color: Verre.accent; rightPadding: 2 }
            Repeater { model: [5, 10, 25, 45, 60]; delegate: Pill { required property int modelData; text: modelData + " min"; onClicked: Verre.startTimer(modelData) } }
        }
    }

    Item {
        id: head
        anchors { left: parent.left; right: parent.right; top: timer.bottom; margins: 26; topMargin: 16 }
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
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 18; topMargin: 10 }
        clip: true
        spacing: 8
        model: h.active ? Verre.history.slice().reverse() : []
        delegate: NotifCard { required property var modelData; n: modelData; width: list.width }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Verre.ms(220) } }
        displaced: Transition { NumberAnimation { property: "y"; duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: Verre.cfg.dnd ? "Do not disturb · all quiet" : "All quiet"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }
}
