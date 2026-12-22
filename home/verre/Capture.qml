import QtQuick
import Quickshell.Io
import Quickshell.Hyprland

// Top drawer: screenshots go to ~/Pictures/Verre and the clipboard, videos to ~/Videos/Verre.
Item {
    id: c
    property bool active: false
    anchors.fill: parent
    property int current: 0
    onActiveChanged: if (active) forceActiveFocus()
    readonly property string output: Hyprland.focusedMonitor?.name ?? ""
    readonly property var actions: [
        { key: "region", icon: "screenshot_region", name: "Region" },
        { key: "window", icon: "select_window", name: "Window" },
        { key: "screen", icon: "desktop_windows", name: "Screen" },
        { key: "colour", icon: "colorize", name: "Colour" },
        { key: "record", icon: Verre.recording ? "stop_circle" : "radio_button_checked", name: Verre.recording ? "Stop" : "Video" }
    ]
    function run(key) {
        Verre.stage = ""
        if (key === "record" && Verre.recording) Verre.act(["stop"])
        else if (key === "record") { rec.command = ["python3", Verre.control, "record", output]; rec.running = true }
        // Freeze after the drawer has slid away, or it ends up in the picture.
        else if (key === "region") afterClose.restart()
        else if (key === "colour") dropper.running = true
        else if (!shot.running) { shot.command = ["python3", Verre.control, key, output]; shot.running = true }
    }
    Timer { id: afterClose; interval: 320; onTriggered: Verre.shootNow() }
    Process {
        id: dropper
        command: ["sh", "-c", "sleep .32; exec hyprpicker -a -f hex"]
        stdout: StdioCollector { onStreamFinished: if (text.trim()) Verre.say("Copied · " + text.trim()) }
    }
    Process {
        id: shot
        stdout: StdioCollector { onStreamFinished: if (text.trim()) Verre.say("Screenshot copied · " + text.trim().split("/").pop()) }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) Verre.say(text.trim()) }
    }
    Process {
        id: rec
        onRunningChanged: Verre.recording = running
        stdout: StdioCollector { onStreamFinished: if (text.trim()) Verre.say("Video saved · " + text.trim().split("/").pop()) }
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) Verre.stage = ""
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) current = (current + 1) % actions.length
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) current = (current + actions.length - 1) % actions.length
        else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_5) run(actions[event.key - Qt.Key_1].key)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) run(actions[current].key)
        else return
        event.accepted = true
    }
    Row {
        anchors.centerIn: parent
        spacing: 12
        Repeater {
            model: c.actions
            delegate: MouseArea {
                id: b
                required property var modelData
                required property int index
                readonly property bool hot: c.current === index
                width: 104; height: 80
                hoverEnabled: true
                onEntered: c.current = index
                onClicked: c.run(modelData.key)
                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    color: b.hot ? Qt.alpha(Verre.accent, .16) : Verre.raised
                    border.color: b.hot ? Qt.alpha(Verre.accent, .4) : "transparent"
                    scale: b.hot ? 1.05 : 1
                    Behavior on scale { NumberAnimation { duration: Verre.ms(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 4
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: b.modelData.icon; font.family: Verre.icons; font.pixelSize: 28; color: Verre.accent }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: b.modelData.name; font.family: Verre.face; font.pixelSize: 13; color: Verre.ink }
                }
            }
        }
    }
}
