//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

// The login screen: the lock's own face in front of greetd. nix/greeter.nix starts it, watches
// that it draws, and puts a text login in its place when it does not or when F10 asks for it.
ShellRoot {
    id: root
    readonly property string user: Quickshell.env("VERRE_USER")
    readonly property string name: Quickshell.env("VERRE_NAME")
    readonly property string session: Quickshell.env("VERRE_SESSION")
    readonly property string notes: Quickshell.env("VERRE_NOTES")
    readonly property string keys: Quickshell.env("VERRE_KEYS")
    function note(name) { Quickshell.execDetached(["touch", notes + "/" + name]) }

    QtObject {
        id: l
        property string picture: ""
        property string typed: ""
        property string phase: "idle"       // idle | checking | wrong | opening
        property int held: 0
        onTypedChanged: if (typed.length) { held = typed.length; spilling.stop(); spill = 0 }
        readonly property int count: phase === "checking" || phase === "opening" || spilling.running ? held : typed.length
        property bool caps: false
        property int refused: 0
        property real ring: phase === "checking" || phase === "opening" ? 1 : 0
        Behavior on ring { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.InOutCubic } }
        property real angle: 0
        property real spill: 0
        property real leave: 0
        onPhaseChanged: if (phase === "wrong") spilling.restart()
        property bool drawn: false
        function painted() { if (!drawn) { drawn = true; root.note("alive"); arrival.start() } }
        function submit() {
            if (!typed.length || phase === "checking" || phase === "opening") return
            phase = "checking"
            Greetd.createSession(root.user)
        }
        // greetd reports one refusal both as a failure and as an error.
        function refuse() { if (phase !== "checking") return; typed = ""; refused++; phase = "wrong" }
    }
    NumberAnimation { target: l; property: "angle"; running: l.phase === "checking"; from: 0; to: 2 * Math.PI; duration: 1500; loops: Animation.Infinite }
    NumberAnimation { id: spilling; target: l; property: "spill"; from: 0; to: 1; duration: Verre.ms(720); easing.type: Easing.InQuad; onFinished: l.spill = 0 }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) { if (responseRequired) Greetd.respond(l.typed); else if (!error) Greetd.respond("") }
        function onAuthFailure(message) { l.refuse() }
        function onError(error) { console.warn("greetd:", error); l.refuse() }
        function onReadyToLaunch() { l.typed = ""; l.phase = "opening"; closing.restart() }
    }

    // What the screen does besides asking.
    QtObject {
        id: scene
        property real pour: 0
        property real glint: -2000
        property string greeting: {
            const h = new Date().getHours()
            return "Good " + (h >= 5 && h < 12 ? "morning" : h >= 12 && h < 18 ? "afternoon" : "evening") + ", " + root.name
        }
        // The picture slides behind the digits, in and out of a slow figure of eight, until
        // nobody has been there for a while.
        property real time: 0
        property bool awake: true
        readonly property vector2d drift: Qt.vector2d(.030 * Math.sin(time / 9), .022 * Math.sin(time / 6.5))
    }
    Timer { running: l.drawn && scene.awake && !dark.on; repeat: true; interval: 40; onTriggered: scene.time += interval / 1000 }
    Timer { id: still; running: l.drawn; interval: 120000; onTriggered: scene.awake = false }
    function stir() { scene.awake = true; still.restart() }

    ParallelAnimation {
        id: arrival
        NumberAnimation { target: scene; property: "pour"; from: .04; to: 1; duration: Verre.ms(1700); easing.type: Easing.OutSine }
        SequentialAnimation {
            PauseAnimation { duration: Verre.ms(1350) }
            NumberAnimation { target: scene; property: "glint"; from: -900; to: 900; duration: Verre.ms(1300); easing.type: Easing.InOutSine }
            ScriptAction { script: scene.glint = -2000 }
        }
    }
    // Animations need frames; the clock must be there even if none came.
    Timer { running: l.drawn; interval: Verre.ms(1800) + 2500; onTriggered: scene.pour = 1 }
    Timer { running: l.drawn; interval: Verre.ms(1800) + 5000; onTriggered: scene.greeting = "" }

    // The drops gather, light crosses the time, and it stays: the session opens out of it.
    SequentialAnimation {
        id: closing
        ParallelAnimation {
            NumberAnimation { target: l; property: "leave"; to: .16; duration: Verre.ms(300) }
            NumberAnimation { target: scene; property: "glint"; from: -700; to: 900; duration: Verre.ms(520); easing.type: Easing.InOutSine }
        }
        ScriptAction { script: { root.note("done"); /* greetd hands it to a shell as one line */ Greetd.launch([root.session], [], true) } }
    }

    // Nobody there: the screens go off, and what was half typed goes with them.
    QtObject { id: dark; property bool on: false }
    IdleMonitor {
        timeout: Number(Quickshell.env("VERRE_DARK")) || 300
        onIsIdleChanged: {
            if (l.phase === "checking" || l.phase === "opening") return
            dark.on = isIdle
            if (isIdle) { l.typed = ""; power.leave() } else { waking.restart(); root.stir() }
            Hyprland.dispatch(`hl.dsp.dpms({ action = "${isIdle ? "off" : "on"}" })`)
        }
    }
    // The space bar pressed to wake them is not part of a password.
    Timer { id: waking; interval: 500 }

    // Sleep, restart, shut down: Tab or the pointer picks one, and it only acts when asked twice.
    QtObject {
        id: power
        readonly property var all: [
            { icon: "bedtime", text: "Sleep", verb: "suspend" },
            { icon: "restart_alt", text: "Restart", verb: "reboot" },
            { icon: "power_settings_new", text: "Shut down", verb: "poweroff" }
        ]
        property int at: -1
        property bool armed: false
        property string failed: ""
        function pick(i) { if (i === at) return; armed = false; failed = ""; at = i }
        function leave() { pick(-1) }
        function press() {
            if (at < 0) return
            if (!armed) { armed = true; disarm.restart(); return }
            const what = all[at]
            armed = false; at = -1
            doing.command = ["systemctl", what.verb]
            doing.text = what.text
            doing.running = true
        }
    }
    Timer { id: disarm; interval: 4000; onTriggered: power.armed = false }
    Process { id: doing; property string text: ""; onExited: code => { if (code) power.failed = doing.text + " was refused" } }

    function key(event) {
        event.accepted = true
        root.stir()
        if (event.key === Qt.Key_F10) { Qt.quit(); return }
        if (l.phase === "checking" || l.phase === "opening") return
        if (waking.running && event.text === " ") return
        const n = power.all.length, back = event.key === Qt.Key_Backtab || event.key === Qt.Key_Left
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab || power.at >= 0 && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            power.pick(back ? (power.at < 0 ? n - 1 : power.at - 1) : power.at + 1 >= n ? -1 : power.at + 1)
            return
        }
        if (/^[a-z]$/i.test(event.text)) l.caps = (event.text === event.text.toUpperCase()) !== !!(event.modifiers & Qt.ShiftModifier)
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (power.at >= 0) power.press(); else l.submit(); return }
        if (event.key === Qt.Key_Escape && power.at >= 0) { power.leave(); return }
        if (event.key === Qt.Key_Backspace) l.typed = l.typed.slice(0, -1)
        else if (event.key === Qt.Key_Escape) l.typed = ""
        else if (event.text && event.text.charCodeAt(0) >= 32) { power.leave(); l.typed += event.text; l.phase = "idle" }
    }

    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: win
            required property var modelData
            readonly property bool main: modelData === Quickshell.screens[0]
            screen: modelData
            color: "#000000"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            LockFace {
                id: face
                lock: l; enter: 1; leave: l.leave
                pour: scene.pour; glint: scene.glint; zoom: .07; drift: scene.drift
                greeting: scene.greeting
                refusal: l.refused < 3 ? "Wrong password" : "Wrong password, " + l.refused + " times. Keyboard: " + root.keys
                focus: true
                Keys.onPressed: event => root.key(event)
            }
            Row {
                id: buttons
                visible: win.main
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - 92 * face.unit + 20 * (1 - face.calm)
                spacing: 12 * face.unit
                opacity: face.calm
                Repeater {
                    model: power.all
                    delegate: MouseArea {
                        id: b
                        required property var modelData
                        required property int index
                        readonly property bool on: power.at === index
                        readonly property bool armed: on && power.armed
                        readonly property real size: 48 * face.unit
                        width: size + (on ? label.implicitWidth + 16 * face.unit : 0); height: size
                        Behavior on width { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                        hoverEnabled: true
                        // Only a pointer that moves chooses, not a button appearing under it.
                        onPositionChanged: { root.stir(); power.pick(index) }
                        onExited: if (on) power.leave()
                        onClicked: { power.pick(index); power.press() }
                        Rectangle {
                            anchors.fill: parent; radius: height / 2
                            color: b.armed ? Verre.accent : b.on ? Qt.tint("#000000", Qt.alpha(Verre.accent, .22)) : Verre.raised
                            Behavior on color { ColorAnimation { duration: Verre.ms(180) } }
                        }
                        Item {
                            anchors.fill: parent; clip: true
                            Text {
                                id: glyph
                                width: b.size; height: b.size; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                text: b.modelData.icon; font.family: Verre.icons; font.pixelSize: 21 * face.unit
                                color: b.armed ? "#000000" : b.on ? Verre.accent : Verre.mute
                                Behavior on color { ColorAnimation { duration: Verre.ms(180) } }
                            }
                            Text {
                                id: label
                                x: b.size - 5 * face.unit; anchors.verticalCenter: parent.verticalCenter
                                text: b.armed ? b.modelData.text + "? Press again" : b.modelData.text
                                opacity: b.on ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Verre.ms(160) } }
                                color: b.armed ? "#000000" : Verre.ink
                                font.family: Verre.face; font.pixelSize: 16 * face.unit
                            }
                        }
                    }
                }
            }
            component Aside: Text {
                visible: win.main
                y: parent.height - 68 * face.unit - height / 2
                opacity: .75 * face.calm
                color: Verre.mute; font.family: Verre.face; font.pixelSize: 14 * face.unit
            }
            Aside { x: 40 * face.unit; text: power.failed || "Keyboard  " + root.keys }
            Aside { anchors { right: parent.right; rightMargin: 40 * face.unit } text: "F10  text login" }
        }
    }
}
