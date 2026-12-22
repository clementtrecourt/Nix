import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// What the lock looks like: black glass, and the time as the one window left in it, onto the
// wallpaper (shaders/lock.frag). Each typed character is a drop that falls from the clock.
// Drawn both on the overlay that closes and opens over the desktop, and on the session-lock
// surface itself, so swapping one for the other is invisible.
Item {
    id: f
    required property var lock
    property real enter: 1   // 0 desktop -> 1 closed
    property real leave: 0   // 0 closed -> 1 desktop
    // For the login screen, where nothing was there before: the digits fill, the picture lives.
    property real pour: 1
    property real glint: -2000
    property real zoom: 0
    property vector2d drift: Qt.vector2d(0, 0)
    property string greeting: ""
    property string refusal: "Wrong password"
    anchors.fill: parent

    function at(v, a, b) { return Math.max(0, Math.min(1, (v - a) / (b - a))) }
    function smooth(v, a, b) { const t = at(v, a, b); return t * t * (3 - 2 * t) }
    readonly property real unit: Math.min(width / 1920, height / 1080)
    readonly property real middle: height * .43
    readonly property real row: height * .43 + 268 * unit
    // Everything that is not glass comes last and goes first.
    property bool settled: false
    Timer { running: true; interval: 300; onTriggered: f.settled = true }
    readonly property real calm: smooth(enter, .72, 1) * smooth(pour, .5, 1) * (1 - smooth(leave, 0, .22))

    Connections { target: f.Window.window; function onFrameSwapped() { f.lock.painted() } }

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property string hour: Qt.formatTime(clock.date, "HHmm")
    property string before: "0000"
    property string shown: "0000"
    Component.onCompleted: before = shown = hour
    onHourChanged: {
        if (!settled) { before = shown = hour; return }
        before = shown; shown = hour; turn = 0; turning.restart()
    }
    property real turn: 1
    NumberAnimation { id: turning; target: f; property: "turn"; to: 1; duration: Verre.ms(900); easing.type: Easing.InOutCubic }
    function four(s) { return Qt.vector4d(+s[0], +s[1], +s[2], +s[3]) }
    // A 1 needs less room.
    function room(s) {
        const w = s.split("").map(c => c === "1" ? 124 : 192), all = w[0] + w[1] + 66 + w[2] + w[3]
        let x = -all / 2
        const out = []
        for (let i = 0; i < 4; i++) { if (i === 2) { out.push(x + 33); x += 66 } out.push(x + w[i] / 2); x += w[i] }
        return out                     // first two, colon, last two
    }
    readonly property var places: { const a = room(before), b = room(shown); return b.map((x, i) => a[i] + (x - a[i]) * turn) }

    Image {
        id: picture
        anchors.fill: parent
        visible: false
        // A copy that cannot be read must not leave the glass empty.
        property bool failed: false
        readonly property string path: (failed ? "" : f.lock.picture) || Verre.cfg.wallpaperThumb || Verre.cfg.wallpaper
        onStatusChanged: if (status === Image.Error) failed = true
        source: path ? "file://" + path : ""
        sourceSize: Qt.size(width, height)
        fillMode: Image.PreserveAspectCrop
        // In the window's first frame, or the lock surface would show black digits at the swap.
        asynchronous: false
        // Same-sized screens would share one transient texture (one stays black).
        cache: false
    }
    Connections { target: f.lock; function onPictureChanged() { picture.failed = false } }
    ShaderEffectSource { id: pane; sourceItem: picture; live: false; mipmap: true; visible: false; Component.onCompleted: scheduleUpdate(); Connections { target: picture; function onStatusChanged() { pane.scheduleUpdate() } function onSourceChanged() { pane.scheduleUpdate() } } }

    // Sixteen drops at most; a longer password only stops adding to the row.
    Repeater {
        id: slots
        model: 16
        delegate: Item {
            id: drop
            required property int index
            readonly property bool on: index < f.lock.count
            property real fell: 0
            property real big: 0
            onOnChanged: on ? (away.stop(), fall.restart()) : (fall.stop(), away.restart())
            Component.onCompleted: if (on) { fell = 1; big = 1 }
            ParallelAnimation {
                id: fall
                NumberAnimation { property: "fell"; target: drop; from: 0; to: 1; duration: Verre.ms(520); easing.type: Easing.OutBounce; easing.amplitude: .55 }
                NumberAnimation { property: "big"; target: drop; from: .3; to: 1; duration: Verre.ms(200); easing.type: Easing.OutCubic }
            }
            NumberAnimation { id: away; property: "big"; target: drop; to: 0; duration: Verre.ms(160); easing.type: Easing.InCubic }
        }
    }
    function pack(key, i) { return Qt.vector4d(...[0, 1, 2, 3].map(j => slots.count > i * 4 + j ? slots.itemAt(i * 4 + j)?.[key] ?? 0 : 0)) }
    // Slides instead of jumping when a drop joins or leaves the row.
    property real count: Math.min(16, lock.count)
    Behavior on count { NumberAnimation { duration: Verre.ms(260); easing.type: Easing.OutCubic } }

    ShaderEffect {
        id: glass
        anchors.fill: parent
        property var wall: pane
        property color accent: Verre.accent
        property color tint: f.lock.phase === "wrong" ? "#ff6b60" : Verre.accent
        property vector4d now: f.four(f.shown)
        property vector4d old: f.four(f.before)
        // One after the other, from the minutes to the hours.
        property vector4d morph: Qt.vector4d(f.smooth(f.turn, .3, 1), f.smooth(f.turn, .2, .9), f.smooth(f.turn, .1, .8), f.smooth(f.turn, 0, .7))
        property vector4d slots: Qt.vector4d(f.places[0], f.places[1], f.places[3], f.places[4])
        property real colon: f.places[2]
        property vector4d f0: f.pack("fell", 0)
        property vector4d f1: f.pack("fell", 1)
        property vector4d f2: f.pack("fell", 2)
        property vector4d f3: f.pack("fell", 3)
        property vector4d z0: f.pack("big", 0)
        property vector4d z1: f.pack("big", 1)
        property vector4d z2: f.pack("big", 2)
        property vector4d z3: f.pack("big", 3)
        property size full: Qt.size(width, height)
        property vector2d sun: Verre.sun
        property point centre: Qt.point(f.width / 2, f.middle)
        property real unit: f.unit
        property real edge: Verre.cfg.edge
        property real radius: Verre.cfg.radius
        readonly property real shut: { const t = f.at(f.enter, 0, .86); return t < .5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2 }
        readonly property real wide: { const t = f.at(f.leave, .16, 1); return t < .5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2 }
        property real open: f.leave > 0 ? wide : 1 - shut
        property real below: f.leave > 0 ? 1 : 0
        property real row: f.row
        property real count: f.count
        property real ring: f.lock.ring
        property real angle: f.lock.angle
        property real gather: f.smooth(f.leave, 0, .2)
        property real spill: f.lock.spill
        property real lens: f.smooth(f.enter, .5, .92) * (1 - f.smooth(f.leave, .2, .6))
        property real veil: f.smooth(f.enter, 0, .10) * (1 - f.smooth(f.leave, .93, 1))
        // A wrong password shakes the whole clock; a drop landing or the closing give it weight.
        property real shake: f.nod
        property real swell: 1 + .16 * Math.sin(Math.PI * f.at(f.enter, .80, 1)) * (f.enter < 1 ? 1 : 0) + f.beat
        property real pour: f.pour
        property real glint: f.glint
        property real wave: f.wave
        property real zoom: f.zoom
        property vector2d drift: f.drift
        fragmentShader: Qt.resolvedUrl("shaders/lock.frag.qsb")
    }
    // The glass must never be needed to unlock: without it, the time in plain text.
    Text {
        visible: glass.status === ShaderEffect.Error
        anchors.horizontalCenter: parent.horizontalCenter; y: f.middle - height / 2
        text: Qt.formatTime(clock.date, "HH:mm"); color: Verre.accent; font.family: Verre.face; font.pixelSize: 190 * f.unit
    }

    property real nod: 0
    property real beat: 0
    property real wave: 0
    NumberAnimation { id: rippling; target: f; property: "wave"; from: 0; to: 1; duration: Verre.ms(900); easing.type: Easing.OutQuad }
    Connections {
        target: f.lock
        function onPhaseChanged() { if (f.lock.phase === "wrong") no.restart() }
        function onCountChanged() { if (f.lock.count && f.lock.phase === "idle") { tap.restart(); rippling.restart() } }
    }
    SequentialAnimation {
        id: no
        NumberAnimation { target: f; property: "nod"; to: -16 * f.unit; duration: 70; easing.type: Easing.OutSine }
        NumberAnimation { target: f; property: "nod"; to: 0; duration: 760; easing.type: Easing.OutElastic; easing.amplitude: 1.4; easing.period: .24 }
    }
    SequentialAnimation {
        id: tap
        NumberAnimation { target: f; property: "beat"; to: .035; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: f; property: "beat"; to: 0; duration: 260; easing.type: Easing.OutCubic }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: f.middle - 232 * f.unit - 14 * (1 - f.calm)
        text: Qt.locale("en_GB").toString(clock.date, "dddd d MMMM")
        opacity: f.calm
        color: Qt.alpha(Verre.ink, .82)
        font.family: Verre.face; font.pixelSize: 25 * f.unit; font.letterSpacing: .4
    }
    // What to do, or what went wrong. In the place of the drops when there are none.
    Text {
        id: hint
        readonly property bool alone: f.lock.count === 0
        readonly property string say: f.lock.phase === "wrong" ? f.refusal : f.lock.caps ? "Caps Lock is on" : alone && f.lock.phase === "idle" ? f.greeting || "Type your password" : ""
        property real show: 1
        function put() { text = say; color = f.lock.phase === "wrong" ? "#ff8a80" : f.lock.caps ? Verre.accent : f.greeting ? Verre.ink : Verre.mute }
        Component.onCompleted: put()
        onSayChanged: if (f.settled) swap.restart(); else put()
        // One sentence leaves before the next one comes.
        SequentialAnimation {
            id: swap
            NumberAnimation { target: hint; property: "show"; to: 0; duration: Verre.ms(140) }
            ScriptAction { script: if (hint.say) hint.put() }
            NumberAnimation { target: hint; property: "show"; to: hint.say ? 1 : 0; duration: Verre.ms(240) }
        }
        anchors.horizontalCenter: parent.horizontalCenter
        y: f.row - height / 2 + (alone && !f.lock.spill ? 0 : 46 * f.unit)
        Behavior on y { enabled: f.settled; NumberAnimation { duration: Verre.ms(300); easing.type: Easing.OutCubic } }
        opacity: f.calm * show
        font.family: Verre.face; font.pixelSize: 19 * f.unit
    }

    // What goes on meanwhile. Counts only: what the messages say stays behind the lock.
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
    readonly property int waiting: Sea.agents.filter(a => a.state === "waiting").length
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 84 * f.unit + 20 * (1 - f.calm)
        opacity: f.calm
        spacing: 10
        Rectangle {
            visible: !!f.player?.trackTitle
            width: song.width + 20; height: 48; radius: 24; color: Verre.raised
            Row {
                id: song
                x: 6; anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Pill { size: 36; icon: f.player?.isPlaying ? "pause" : "play_arrow"; on: !!f.player?.isPlaying; onClicked: f.player.togglePlaying() }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Text { width: Math.min(implicitWidth, 260); elide: Text.ElideRight; textFormat: Text.PlainText; text: f.player?.trackTitle ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                    Text { width: Math.min(implicitWidth, 260); elide: Text.ElideRight; textFormat: Text.PlainText; visible: text !== ""; text: f.player?.trackArtist ?? ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 11 }
                }
                Pill { size: 36; icon: "skip_next"; enabled: !!f.player?.canGoNext; onClicked: f.player.next() }
            }
        }
        Repeater {
            model: [
                { icon: "notifications", n: Verre.unread, text: Verre.unread === 1 ? "1 notification" : Verre.unread + " notifications" },
                { icon: "front_hand", n: f.waiting, text: f.waiting === 1 ? "1 agent needs you" : f.waiting + " agents need you" },
                { icon: "timer", n: Verre.timing ? 1 : 0, text: Math.ceil(Verre.timerLeft / 60000) + " min left" }
            ].filter(i => i.n > 0)
            delegate: Rectangle {
                required property var modelData
                width: tag.width + 32; height: 48; radius: 24; color: Verre.raised
                Row {
                    id: tag
                    anchors.centerIn: parent
                    spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.icon; font.family: Verre.icons; font.pixelSize: 19; color: Verre.accent }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.text; font.family: Verre.face; font.pixelSize: 13; color: Verre.ink }
                }
            }
        }
    }
}
