import QtQuick
import Quickshell.Hyprland

// Right drawer. Leaving the session takes two presses: the first one arms the button.
Item {
    id: p
    property bool active: false
    anchors.fill: parent
    property string armed: ""
    property int current: 0
    onActiveChanged: { armed = ""; current = 0; if (active) forceActiveFocus() }
    readonly property var actions: [
        { key: "lock", icon: "lock", name: "Verrouiller", risky: false },
        { key: "suspend", icon: "bedtime", name: "Veille", risky: false },
        { key: "logout", icon: "logout", name: "Quitter", risky: true },
        { key: "reboot", icon: "restart_alt", name: "Redémarrer", risky: true },
        { key: "poweroff", icon: "power_settings_new", name: "Éteindre", risky: true }
    ]
    function run(a) {
        if (a.risky && armed !== a.key) { armed = a.key; return }
        Verre.stage = ""
        if (a.key === "lock") Verre.lockNow()
        else if (a.key === "logout") Hyprland.dispatch("hl.dsp.exit()")
        else Verre.act([a.key])
    }
    Timer { running: p.armed !== ""; interval: 3000; onTriggered: p.armed = "" }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) Verre.stage = ""
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) current = (current + 1) % actions.length
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) current = (current + actions.length - 1) % actions.length
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) run(actions[current])
        else return
        event.accepted = true
    }

    Column {
        anchors { right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter }
        spacing: 10
        Repeater {
            model: p.actions
            delegate: MouseArea {
                id: b
                required property var modelData
                required property int index
                readonly property bool hot: p.current === index
                readonly property bool armed: p.armed === modelData.key
                width: 64; height: 64
                hoverEnabled: true
                onEntered: p.current = index
                onClicked: p.run(modelData)
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: b.armed ? Verre.accent : b.hot ? Qt.alpha(Verre.accent, .16) : Verre.raised
                    scale: b.hot ? 1.08 : 1
                    Behavior on color { ColorAnimation { duration: Verre.ms(180) } }
                    Behavior on scale { NumberAnimation { duration: Verre.ms(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                }
                Text {
                    anchors.centerIn: parent
                    text: b.modelData.icon
                    font.family: Verre.icons
                    font.pixelSize: 28
                    color: b.armed ? Verre.surface : Verre.accent
                }
                Text {
                    // Label floats left of the button, inside the screen.
                    anchors { right: parent.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    visible: b.hot
                    text: b.armed ? "Encore une fois" : b.modelData.name
                    color: Verre.ink
                    font.family: Verre.face
                    font.pixelSize: 14
                }
            }
        }
    }
}
