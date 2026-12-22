import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pipewire

// Over the game: the glass comes in from the left with what one stops for. PS button or Super+G.
PanelWindow {
    id: w
    color: "transparent"
    WlrLayershell.namespace: "verre-pause"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Play.paused ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    property bool ready: false
    // In the colours of the game.
    Component.onCompleted: { Verre.previewThumb = Play.current?.game.cover ?? ""; Qt.callLater(() => ready = true) }
    Component.onDestruction: Verre.previewThumb = ""

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var game: Play.current?.game ?? last
    property var last: null
    Connections { target: Play; function onCurrentChanged() { if (Play.current) w.last = Play.current.game } }
    property int row: 0
    property bool armed: false
    Timer { running: w.armed; interval: 3000; onTriggered: w.armed = false }
    readonly property var rows: [
        { icon: "play_arrow", name: "Resume", go: () => Play.paused = false },
        { icon: "volume_up", name: "Volume" },
        { icon: Verre.unread ? "notifications" : "notifications_none", name: Verre.unread ? Verre.unread + " waiting" : "No notifications", go: () => reading = !reading },
        { icon: "power_settings_new", name: armed ? "Press again" : "Close the game", go: () => { if (armed) Play.quit(); else armed = true } }
    ]
    property bool reading: false
    function step(n) { row = (row + n + rows.length) % rows.length; armed = false; Verre.sound("tick") }
    function turn(n) { if (row === 1 && sink?.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(1, sink.audio.volume + n * .05)) } }
    Connections {
        target: Play
        function onPushed(name) {
            if (name === "east" || name === "start") Play.paused = false
            else if (name === "up" || name === "down") w.step(name === "up" ? -1 : 1)
            else if (name === "left" || name === "right") w.turn(name === "left" ? -1 : 1)
            else if (name === "south") w.rows[w.row].go?.()
        }
    }
    Rectangle { anchors.fill: parent; color: "#000000"; opacity: .5 * Math.min(1, card.reveal) }
    MouseArea { anchors.fill: parent; onClicked: Play.paused = false }
    Blob { edge: 0; radius: 0; drawers: [card] }
    Drawer {
        id: card
        edge: "left"; frame: 0; round: 40
        open: w.ready && Play.paused
        length: body.implicitHeight + 72; depth: 420
        Behavior on length { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
        focus: true
        Keys.onPressed: event => {
            Play.byPad = false
            if (event.key === Qt.Key_Escape) Play.paused = false
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) w.step(1)
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) w.step(-1)
            else if (event.key === Qt.Key_Left) w.turn(-1)
            else if (event.key === Qt.Key_Right) w.turn(1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) w.rows[w.row].go?.()
            else return
            event.accepted = true
        }
        Column {
            id: body
            x: 36; y: 36; width: parent.width - 64
            spacing: 10
            Row {
                spacing: 18
                Item {
                    width: 104; height: 156
                    Image { id: cover; width: 480; height: 720; visible: false; source: w.game?.cover ? "file://" + w.game.cover : ""; asynchronous: true; cache: false; mipmap: true }
                    ShaderEffect {
                        readonly property real pad: 30
                        anchors { fill: parent; margins: -pad }
                        property var source: cover
                        property color accent: Verre.accent
                        property size full: Qt.size(width, height)
                        property vector2d sun: Verre.sun
                        property real tilt: 0
                        property real chosen: 1
                        property real shine: 0
                        property real has: cover.status === Image.Ready ? 1 : 0
                        fragmentShader: Qt.resolvedUrl("shaders/slab.frag.qsb")
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Text { text: Qt.formatTime(clock.date, "HH:mm"); color: Verre.accent; font.family: Verre.face; font.pixelSize: 54; font.weight: Font.Light; font.letterSpacing: -2 }
                    Text { width: 210; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText; text: w.game?.name ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: 18; font.weight: Font.Medium }
                    Text { text: Play.current ? "Playing for " + Play.span(Math.max(0, clock.date.getTime() - Play.current.since) / 60000) : ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
                }
            }
            Item { width: 1; height: 8 }
            Repeater {
                model: w.rows.length
                delegate: MouseArea {
                    id: line
                    required property int index
                    readonly property var r: w.rows[index]
                    readonly property bool hot: w.row === index
                    width: body.width; height: 54
                    hoverEnabled: true
                    onPositionChanged: w.row = index
                    onClicked: r.go?.()
                    Rectangle { anchors.fill: parent; radius: 27; color: line.index === 3 && w.armed ? Verre.accent : line.hot ? Qt.alpha(Verre.accent, .16) : Verre.raised; Behavior on color { ColorAnimation { duration: Verre.ms(140) } } }
                    Text { x: 18; anchors.verticalCenter: parent.verticalCenter; text: line.r.icon; font.family: Verre.icons; font.pixelSize: 23; color: line.index === 3 && w.armed ? Verre.surface : Verre.accent }
                    Text { x: 56; anchors.verticalCenter: parent.verticalCenter; visible: line.index !== 1; text: line.r.name; font.family: Verre.face; font.pixelSize: 16; color: line.index === 3 && w.armed ? Verre.surface : Verre.ink }
                    Bar { visible: line.index === 1; x: 56; width: parent.width - 80; anchors.verticalCenter: parent.verticalCenter; value: w.sink?.audio?.volume ?? 0; onMoved: to => { w.sink.audio.muted = false; w.sink.audio.volume = to } }
                }
            }
            Column {
                width: body.width; spacing: 8
                visible: w.reading && Verre.history.length > 0
                Repeater { model: w.reading ? Verre.history.slice(-3).reverse() : []; delegate: NotifCard { required property var modelData; n: modelData; width: body.width } }
            }
        }
        SystemClock { id: clock; precision: SystemClock.Minutes }
    }
}
