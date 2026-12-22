import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// What Noctalia did for the session: lock after 10 minutes idle, screens off a minute later,
// and lock before a suspend. Idle inhibitors (a playing video) hold both timers.
Scope {
    id: session
    required property var lockScreen

    // The compositor only counts keyboard and mouse as activity, so someone playing with a
    // controller was locked out mid-game. While a game is open, or for ten minutes after a
    // controller was last used, the idle timers do not exist; they start over from zero after.
    readonly property var games: /^(steam_app_.*|gamescope|.*\.exe|wine.*|minecraft.*|eden|yuzu|ryujinx|mgba|.*mgba.*|retroarch|.*retroarch.*|dolphin-emu|pcsx2.*|rpcs3)$/i
    // A full-screen window of any other program is taken for a game, except these.
    readonly property var desktopApps: /(kitty|zed|zen|helium|brave|chrome|firefox|t3code|teams|spotify|yazi|verre-files|anydesk)/i
    readonly property bool gaming: Play.playing || ToplevelManager.toplevels.values.some(t => games.test(t.appId)
        || (t.fullscreen && !desktopApps.test(t.appId)))
        || Hyprland.toplevels.values.some(t => t.lastIpcObject?.contentType === "game")
    readonly property bool held: gaming || padTimer.running
    onHeldChanged: { Verre.idleHeld = held; if (held) wake() }
    function wake() {
        if (!dark) return
        dark = false
        Hyprland.dispatch('hl.dsp.dpms({ action = "on" })')
    }
    property bool dark: false
    // The previous shell may have gone while the screens were off: only it knew to wake them.
    Component.onCompleted: { dark = true; wake() }
    Timer { id: padTimer; interval: 600000 }
    Process {
        id: pads
        running: true
        command: ["python3", Quickshell.shellDir + "/control/padwatch.py"]
        // Without it a controller no longer holds the lock off: never leave it dead.
        onExited: revive.restart()
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (line === "pad") { padTimer.restart(); session.wake() }
                else if (!session.lockScreen.locked) Play.pad(line)
            }
        }
        onStarted: if (Play.listening) write("listen\n")
    }

    Connections { target: Play; function onListeningChanged() { if (pads.running) pads.write(Play.listening ? "listen\n" : "ignore\n") } }
    Timer { id: revive; interval: 3000; onTriggered: pads.running = true }

    IdleMonitor {
        enabled: !session.held
        timeout: 600
        onIsIdleChanged: if (isIdle && !session.held) session.lockScreen.lock(false, "idle")
    }
    IdleMonitor {
        enabled: !session.held
        timeout: 660
        onIsIdleChanged: {
            if (!isIdle) session.wake()
            else if (!session.held) { session.dark = true; Hyprland.dispatch('hl.dsp.dpms({ action = "off" })') }
        }
    }
    Process {
        running: true
        command: ["python3", Verre.control, "sleepwatch"]
        // Instant: the machine is about to sleep, there is no time for the closing animation.
        stdout: SplitParser { onRead: line => { if (line === "sleep") session.lockScreen.lock(true, "sleep") } }
    }
}
