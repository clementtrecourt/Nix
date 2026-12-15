import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam

// Lock: the lock face bounces in on an overlay above the desktop, the session lock engages
// on the identical finished picture, and unlocking plays the exit on the overlay again.
// Typed keys live here so every screen shows the same dots.
Scope {
    id: l
    property bool locked: false
    property string typed: ""
    property string phase: "idle"   // idle | closing | checking | wrong | opening
    property real enter: 0
    property real leave: 0

    function lock(instant) {
        if (locked || phase === "closing") return
        typed = ""
        opening.stop()
        leave = 0
        if (instant) { enter = 1; locked = true; phase = "idle"; return }
        phase = "closing"
        entering.restart()
    }
    function submit() {
        if (!typed.length || pam.active) return
        phase = "checking"
        pam.start()
    }

    NumberAnimation {
        id: entering
        target: l; property: "enter"; from: 0; to: 1
        duration: Verre.ms(640)
        onFinished: { l.locked = true; l.phase = "idle" }
    }
    SequentialAnimation {
        id: opening
        // The overlay maps under the lock with the same picture first, so dropping the lock
        // shows no change.
        PauseAnimation { duration: 90 }
        ScriptAction { script: l.locked = false }
        NumberAnimation { target: l; property: "leave"; from: 0; to: 1; duration: Verre.ms(560) }
        ScriptAction { script: { l.phase = "idle"; l.enter = 0; l.leave = 0 } }
    }

    // Animations only advance while a window draws frames. If none comes, the lock must
    // still engage, and an unlock must not leave the face covering the desktop.
    Timer {
        running: l.phase === "closing"
        interval: Verre.ms(640) + 500
        onTriggered: { entering.stop(); l.enter = 1; l.locked = true; l.phase = "idle" }
    }
    Timer {
        running: l.phase === "opening"
        interval: Verre.ms(560) + 800
        onTriggered: { opening.stop(); l.locked = false; l.phase = "idle"; l.enter = 0; l.leave = 0 }
    }

    PamContext {
        id: pam
        // /etc/pam.d/verre, declared in modules/hyprland-work.nix.
        config: "verre"
        onPamMessage: if (responseRequired) respond(l.typed)
        onCompleted: result => {
            l.typed = ""
            if (result === PamResult.Success) { l.phase = "opening"; opening.restart() }
            else l.phase = "wrong"
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            required property var modelData
            screen: modelData
            visible: l.phase === "closing" || l.phase === "opening"
            color: "transparent"
            WlrLayershell.namespace: "verre-shutter"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {}
            LockFace { lock: l; enter: l.enter; leave: l.leave }
        }
    }

    WlSessionLock {
        locked: l.locked
        WlSessionLockSurface {
            color: Verre.surface
            LockFace {
                lock: l
                enter: l.enter
                focus: true
                Keys.onPressed: event => {
                    if (l.phase === "checking" || l.phase === "opening") return
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) l.submit()
                    else if (event.key === Qt.Key_Backspace) l.typed = l.typed.slice(0, -1)
                    else if (event.key === Qt.Key_Escape) l.typed = ""
                    else if (event.text && event.text.charCodeAt(0) >= 32) { l.typed += event.text; l.phase = "idle" }
                    event.accepted = true
                }
            }
        }
    }
}
