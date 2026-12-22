import QtQuick
import Quickshell.Hyprland

// Right drawer, one column of buttons: it swells to make room for the name of the one picked.
// Leaving the session takes two presses: the first one arms the button.
Item {
    id: p
    property bool active: false
    anchors.fill: parent
    property string armed: ""
    property int current: 0
    readonly property string label: armed ? "Press again" : actions[current].name
    readonly property real wanted: 64 + 2 * 20 + (name.implicitWidth + 18)
    onActiveChanged: { armed = ""; current = 0; if (active) forceActiveFocus() }
    readonly property var actions: [
        { key: "lock", icon: "lock", name: "Lock", risky: false },
        { key: "suspend", icon: "bedtime", name: "Sleep", risky: false },
        { key: "logout", icon: "logout", name: "Log out", risky: true },
        { key: "reboot", icon: "restart_alt", name: "Restart", risky: true },
        { key: "poweroff", icon: "power_settings_new", name: "Shut down", risky: true }
    ]
    function run(a) {
        if (a.risky && armed !== a.key) { armed = a.key; return }
        Verre.stage = ""
        if (a.key === "lock") Verre.lockNow()
        else if (a.key === "logout") Hyprland.dispatch("hl.dsp.exit()")
        else Verre.act([a.key])
    }
    function pick(i) { if (current !== i) armed = ""; current = i }
    Timer { running: p.armed !== ""; interval: 3000; onTriggered: p.armed = "" }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) Verre.stage = ""
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) pick((current + 1) % actions.length)
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) pick((current + actions.length - 1) % actions.length)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) run(actions[current])
        else return
        event.accepted = true
    }
    // One bead slides behind the icons.
    Rectangle {
        x: buttons.x; width: 64; height: 64; radius: 32
        y: buttons.y + p.current * 74
        color: p.armed ? Verre.accent : Qt.alpha(Verre.accent, .18)
        Behavior on y { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
        Behavior on color { ColorAnimation { duration: Verre.ms(180) } }
    }
    Text {
        id: name
        anchors { right: buttons.left; rightMargin: 14 }
        y: buttons.y + p.current * 74 + (64 - height) / 2
        Behavior on y { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
        text: p.label
        color: p.armed ? Verre.accent : Verre.ink; font.family: Verre.face; font.pixelSize: 15
    }
    Column {
        id: buttons
        anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
        spacing: 10
        Repeater {
            model: p.actions
            delegate: MouseArea {
                required property var modelData
                required property int index
                width: 64; height: 64
                hoverEnabled: true
                onEntered: p.pick(index)
                onClicked: p.run(modelData)
                Text {
                    anchors.centerIn: parent
                    text: parent.modelData.icon
                    font.family: Verre.icons; font.pixelSize: 28
                    color: p.armed === parent.modelData.key ? Verre.surface : p.current === parent.index ? Verre.accent : Qt.alpha(Verre.ink, .7)
                }
            }
        }
    }
}
