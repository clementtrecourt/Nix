//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

// The login screen: the lock's own face in front of greetd. nix/greeter.nix starts it, watches
// that it draws, and puts a text login in its place when it does not or when F10 asks for it.
ShellRoot {
    id: root
    readonly property string user: Quickshell.env("VERRE_USER")
    readonly property string session: Quickshell.env("VERRE_SESSION")
    readonly property string notes: Quickshell.env("VERRE_NOTES")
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
        property real ring: phase === "checking" || phase === "opening" ? 1 : 0
        Behavior on ring { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.InOutCubic } }
        property real angle: 0
        property real spill: 0
        property real leave: 0
        onPhaseChanged: if (phase === "wrong") spilling.restart()
        property bool drawn: false
        function painted() { if (!drawn) { drawn = true; root.note("alive") } }
        function submit() {
            if (!typed.length || phase === "checking" || phase === "opening") return
            phase = "checking"
            Greetd.createSession(root.user)
        }
        function refuse() { typed = ""; phase = "wrong" }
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
    // The drops gather and the time fades; the session opens from the same black.
    SequentialAnimation {
        id: closing
        NumberAnimation { target: l; property: "leave"; to: .16; duration: Verre.ms(260) }
        NumberAnimation { target: curtain; property: "shade"; to: 1; duration: Verre.ms(320) }
        ScriptAction { script: { root.note("done"); /* greetd hands it to a shell as one line */ Greetd.launch([root.session], [], true) } }
    }
    QtObject { id: curtain; property real shade: 1 }
    NumberAnimation { target: curtain; property: "shade"; running: l.drawn; to: 0; duration: 700; easing.type: Easing.OutCubic }

    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            color: "#000000"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: modelData === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            LockFace {
                lock: l; enter: 1; leave: l.leave
                focus: true
                Keys.onPressed: event => {
                    event.accepted = true
                    if (event.key === Qt.Key_F10) { Qt.quit(); return }
                    if (l.phase === "checking" || l.phase === "opening") return
                    if (/^[a-z]$/i.test(event.text)) l.caps = (event.text === event.text.toUpperCase()) !== !!(event.modifiers & Qt.ShiftModifier)
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) l.submit()
                    else if (event.key === Qt.Key_Backspace) l.typed = l.typed.slice(0, -1)
                    else if (event.key === Qt.Key_Escape) l.typed = ""
                    else if (event.text && event.text.charCodeAt(0) >= 32) { l.typed += event.text; l.phase = "idle" }
                }
            }
            Rectangle { anchors.fill: parent; color: "#000000"; opacity: curtain.shade }
            Text { anchors { right: parent.right; bottom: parent.bottom; margins: 26 } text: "F10  text login"; color: Verre.mute; opacity: .6 * (1 - curtain.shade); font.family: Verre.face; font.pixelSize: 13 }
        }
    }
}
