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

    IdleMonitor {
        timeout: 600
        onIsIdleChanged: if (isIdle) session.lockScreen.lock(false)
    }
    IdleMonitor {
        timeout: 660
        onIsIdleChanged: Hyprland.dispatch('hl.dsp.dpms({ action = "' + (isIdle ? "off" : "on") + '" })')
    }
    Process {
        running: true
        command: ["python3", Verre.control, "sleepwatch"]
        // Instant: the machine is about to sleep, there is no time for the closing animation.
        stdout: SplitParser { onRead: line => { if (line === "sleep") session.lockScreen.lock(true) } }
    }
}
