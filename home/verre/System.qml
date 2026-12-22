import QtQuick
import Quickshell
import Quickshell.Io

// Left drawer: the machine as a row of glasses that fill up. Nothing is measured while closed.
Item {
    id: s
    property bool active: false
    anchors.fill: parent
    onActiveChanged: if (active) { forceActiveFocus(); info = ({}) }
    Keys.onEscapePressed: Verre.stage = ""
    property var info: ({})
    // The three busiest programs; in cores, like everywhere else.
    property var busiest: []
    onInfoChanged: if (info.top) busiest = info.top
    Process {
        running: s.active
        command: ["python3", Quickshell.shellDir + "/control/stats.py"]
        stdout: SplitParser { onRead: line => s.info = JSON.parse(line) }
    }
    readonly property var glasses: {
        const i = info, list = [
            { name: "CPU", icon: "memory", level: i.cpu ?? 0, note: i.temp ? Math.round(i.temp) + " °C" : "" },
            { name: "Memory", icon: "memory_alt", level: i.mem ?? 0, note: i.memUsed ? i.memUsed.toFixed(1) + " GB" : "" },
            { name: "Disk", icon: "hard_drive", level: i.disk ?? 0, note: i.diskFree ? Math.round(i.diskFree) + " GB free" : "" }
        ]
        if (typeof i.gpu === "number") list.splice(1, 0, { name: "GPU", icon: "developer_board", level: i.gpu, note: i.gpuTemp ? Math.round(i.gpuTemp) + " °C" : "" })
        return list
    }
    function speed(b) { return b > 1e6 ? (b / 1e6).toFixed(1) + " MB/s" : Math.round((b || 0) / 1e3) + " kB/s" }
    function since(t) { const h = Math.floor(t / 3600); return h > 23 ? Math.floor(h / 24) + " d " + h % 24 + " h" : h + " h " + String(Math.floor(t / 60) % 60).padStart(2, "0") }

    property real phase: 0
    NumberAnimation on phase { running: s.active; from: 0; to: 200 * Math.PI; duration: 260000; loops: Animation.Infinite }

    Column {
        anchors { fill: parent; margins: 26 }
        spacing: 20
        Item {
            width: parent.width; height: 26
            Text { text: "System"; color: Verre.ink; font.family: Verre.face; font.pixelSize: 20; font.weight: Font.Medium }
            Text { anchors { right: parent.right; baseline: parent.children[0].baseline } text: s.info.uptime ? "up " + s.since(s.info.uptime) : ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 12 }
        }
        Row {
            id: row
            width: parent.width; spacing: 14
            Repeater {
                // By count: a new list each second must not rebuild the glasses mid-wave.
                model: s.glasses.length
                delegate: Column {
                    id: glass
                    required property int index
                    readonly property var g: s.glasses[index]
                    width: (row.width - (s.glasses.length - 1) * row.spacing) / s.glasses.length
                    spacing: 8
                    ShaderEffect {
                        id: vial
                        width: parent.width; height: 210
                        property color accent: Verre.accent
                        property size full: Qt.size(width, height)
                        property real level: s.active ? Math.max(0, Math.min(1, glass.g?.level ?? 0)) : 0
                        Behavior on level { NumberAnimation { duration: 1100; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                        property real phase: s.phase + glass.index * 1.9
                        // The surface tosses when the level changes, then settles.
                        property real swing: 0
                        readonly property real wanted: Math.round((glass.g?.level ?? 0) * 25)
                        onWantedChanged: toss.restart()
                        SequentialAnimation {
                            id: toss
                            NumberAnimation { target: vial; property: "swing"; to: 1; duration: 260; easing.type: Easing.OutQuad }
                            NumberAnimation { target: vial; property: "swing"; to: 0; duration: 1500; easing.type: Easing.InOutQuad }
                        }
                        fragmentShader: Qt.resolvedUrl("shaders/vial.frag.qsb")
                        Column {
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 18 }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(Math.max(0, Math.min(1, vial.level)) * 100); color: Verre.ink; font.family: Verre.face; font.pixelSize: 30; font.weight: Font.Light; style: Text.Outline; styleColor: "#30000000" }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "%"; color: Qt.alpha(Verre.ink, .6); font.family: Verre.face; font.pixelSize: 11 }
                        }
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: glass.g?.name ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: 13 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: glass.g?.note || " "; color: Verre.mute; font.family: Verre.face; font.pixelSize: 12 }
                }
            }
        }
        Row {
            spacing: 22
            Repeater {
                model: [{ icon: "arrow_downward", key: "down" }, { icon: "arrow_upward", key: "up" }]
                delegate: Row {
                    required property var modelData
                    spacing: 6
                    Text { anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.icon; font.family: Verre.icons; font.pixelSize: 18; color: Verre.accent }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: s.speed(s.info[parent.modelData.key]); color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                }
            }
        }
        Column {
            width: parent.width; spacing: 6
            Repeater {
                model: s.busiest.length
                delegate: Item {
                    id: who
                    required property int index
                    readonly property var it: s.busiest[index]
                    width: parent.width; height: 20
                    Text { anchors.verticalCenter: parent.verticalCenter; width: 150; elide: Text.ElideRight; textFormat: Text.PlainText; text: who.it?.name ?? ""; color: Qt.alpha(Verre.ink, .85); font.family: Verre.face; font.pixelSize: 13 }
                    Rectangle {
                        x: 160; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 210; height: 5; radius: 3; color: Qt.alpha(Verre.ink, .10)
                        Rectangle { height: 5; radius: 3; color: Verre.accent; width: Math.max(5, parent.width * Math.min(1, who.it?.share ?? 0)); Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } } }
                    }
                    Text { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: Math.round((who.it?.share ?? 0) * 100) + " %"; color: Verre.mute; font.family: Verre.face; font.pixelSize: 12 }
                }
            }
        }
    }
}
