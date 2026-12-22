import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

// Lock: the frame closes over the desktop on an overlay, the session lock engages on the
// identical finished picture, and unlocking opens the overlay again. Typed keys and everything
// that moves live here, so every screen and both kinds of window show the same thing.
Scope {
    id: l
    // Survives a reload of the shell: one that forgot it opened the session without a password.
    // Above the WlSessionLock, which reads it when it takes over from the previous one.
    PersistentProperties { id: kept; reloadableId: "lock"; property bool locked: false; onReloaded: if (locked) l.enter = 1 }
    property alias locked: kept.locked
    Component.onCompleted: lockFile.setText(locked ? "1\n" : "0\n")
    FileView { id: lockFile; path: Quickshell.env("XDG_RUNTIME_DIR") + "/verre-locked"; printErrors: false }
    property string typed: ""
    property string phase: "idle"   // idle | closing | checking | wrong | opening
    property real enter: 0
    property real leave: 0

    readonly property int closingTime: Verre.ms(900)
    readonly property int openingTime: Verre.ms(760)
    // Why and when it last locked: `ipc call verre status` tells, so a lock nobody asked for can be traced.
    property string cause: ""
    function lock(instant, why) {
        if (locked || phase === "closing") return
        cause = (why || "?") + "@" + Qt.formatTime(new Date(), "HH:mm:ss")
        console.info("lock:", cause)
        typed = ""
        opening.stop()
        leave = 0; spill = 0; caps = false
        if (instant) { enter = 1; locked = true; phase = "idle"; return }
        entering.stop()
        enter = 0
        phase = "closing"
        Verre.sound("close")
    }
    // The first frame of the overlay is slow (picture, shader): the closing waits for it instead
    // of running unseen. If it never comes, the timer below locks anyway.
    // Shown once, fully transparent, soon after the start: compiling the shader took most of a
    // second on the first lock.
    property bool warming: false
    Timer { running: true; interval: 4000; onTriggered: if (l.phase === "idle" && !l.locked) { l.warming = true; cooled.start() } }
    Timer { id: cooled; interval: 1500; onTriggered: l.warming = false }
    function painted() { if (phase === "closing" && !entering.running && enter === 0) entering.restart() }
    // Drops on screen: they outlive the typed text while it is checked, spilled or opened.
    property int held: 0
    onTypedChanged: if (typed.length) { if (typed.length > held || !count) Verre.sound("drop", .5); held = typed.length; spilling.stop(); spill = 0 }
    readonly property int count: phase === "checking" || phase === "opening" || spilling.running ? held : typed.length
    property bool caps: false
    // The overlay stays until the compositor has the lock on every screen: dropped at once, the
    // desktop showed for a frame in between.
    property bool covering: false
    onLockedChanged: {
        lockFile.setText(locked ? "1\n" : "0\n")
        covering = locked
        uncover.stop()
    }
    Timer { id: uncover; interval: 400; onTriggered: l.covering = false }
    property real ring: phase === "checking" || phase === "opening" ? 1 : 0
    Behavior on ring { enabled: l.locked; NumberAnimation { duration: Verre.ms(420); easing.type: Easing.InOutCubic } }
    property real angle: 0
    NumberAnimation on angle { running: l.phase === "checking"; from: 0; to: 2 * Math.PI; duration: 1500; loops: Animation.Infinite }
    property real spill: 0
    NumberAnimation { id: spilling; target: l; property: "spill"; from: 0; to: 1; duration: Verre.ms(720); easing.type: Easing.InQuad; onFinished: l.spill = 0 }
    onPhaseChanged: {
        if (phase === "wrong") { spilling.restart(); Verre.sound("wrong") }
        else if (phase === "opening") Verre.sound("open")
    }

    // The wallpaper at screen size, ready before it is needed: the lock surface has to show it in
    // its very first frame.
    property string picture: ""
    readonly property string wanted: Verre.cfg.wallpaper
    onWantedChanged: copy()
    function copy() {
        if (!wanted) return
        const most = (least, f) => Math.round(Math.max(least, ...Quickshell.screens.map(f)))
        still.running = false
        // Written here: as a binding it could still hold the previous path.
        still.command = ["python3", Verre.control, "still", wanted, most(1920, s => s.width * s.devicePixelRatio) + "x" + most(1080, s => s.height * s.devicePixelRatio)]
        still.running = true
    }
    Process {
        id: still
        stdout: StdioCollector { onStreamFinished: if (text.trim()) l.picture = text.trim() }
    }

    // Started, or reloaded, over a session that is already locked: whoever held the lock is gone,
    // and nobody could type a password until this takes it back.
    Process {
        running: true
        command: ["hyprctl", "locked"]
        stdout: SplitParser { onRead: line => { if (line.trim() === "true") l.lock(true, "taken back") } }
    }

    // First start since the machine came up: the login screen ended on the time, so the desktop
    // opens out of it.
    function welcome() {
        if (locked || phase !== "idle") return
        held = 0; enter = 1; leave = 0
        phase = "opening"
        hold = 500          // the desktop is still putting itself together
        opening.restart()
    }
    property int hold: 90
    Process {
        running: true
        command: ["sh", "-c", 'f="$XDG_RUNTIME_DIR/verre-greeted"; [ -e "$f" ] || { : > "$f"; [ -e /var/lib/verre-greeter/look.json ] && echo first; }']
        stdout: SplitParser { onRead: line => { if (line === "first") l.welcome() } }
    }
    function submit() {
        if (!typed.length || pam.active) return
        phase = "checking"
        pam.start()
    }

    NumberAnimation {
        id: entering
        target: l; property: "enter"; from: 0; to: 1
        duration: l.closingTime
        onFinished: { l.locked = true; l.phase = "idle" }
    }
    SequentialAnimation {
        id: opening
        // The overlay maps under the lock with the same picture first, so dropping the lock
        // shows no change.
        PauseAnimation { duration: l.hold }
        ScriptAction { script: l.locked = false }
        NumberAnimation { target: l; property: "leave"; from: 0; to: 1; duration: l.openingTime }
        ScriptAction { script: { l.phase = "idle"; l.enter = 0; l.leave = 0; l.hold = 90 } }
    }

    // Animations only advance while a window draws frames. If none comes, the lock must
    // still engage, and an unlock must not leave the face covering the desktop.
    Timer {
        running: l.phase === "closing"
        interval: closingTime + 900
        onTriggered: { entering.stop(); l.enter = 1; l.locked = true; l.phase = "idle" }
    }
    Timer {
        running: l.phase === "opening"
        interval: openingTime + hold + 800
        onTriggered: { opening.stop(); l.locked = false; l.phase = "idle"; l.enter = 0; l.leave = 0; l.hold = 90 }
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
            visible: l.phase === "closing" || l.phase === "opening" || l.covering || l.warming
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
        onSecureStateChanged: if (secure) uncover.restart()
        WlSessionLockSurface {
            color: Verre.surface
            LockFace {
                lock: l
                enter: l.enter
                focus: true
                Keys.onPressed: event => {
                    if (l.phase === "checking" || l.phase === "opening") return
                    // A capital without Shift, or the reverse.
                    if (/^[a-z]$/i.test(event.text)) l.caps = (event.text === event.text.toUpperCase()) !== !!(event.modifiers & Qt.ShiftModifier)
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
