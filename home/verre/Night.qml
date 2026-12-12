import QtQuick
import Quickshell
import Quickshell.Io

// Blue-light filter. hyprsunset runs only while the filter is on; the colour temperature
// slides there and back over a few seconds instead of switching at once.
Scope {
    id: n
    readonly property int neutral: 6500
    property real temp: neutral
    readonly property bool wanted: Verre.night
    onWantedChanged: apply()
    Component.onCompleted: apply()
    Connections { target: Verre.cfg; function onNightTempChanged() { n.apply() } }

    function apply() {
        if (wanted) {
            if (!daemon.running) { daemon.running = true; warmup.restart(); return }
            slide(Verre.cfg.nightTemp)
        } else if (daemon.running) slide(neutral)
    }
    function slide(to) { fade.to = to; fade.restart() }
    function send() { Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(Math.round(temp))]) }

    Process { id: daemon; command: ["hyprsunset", "-i"] }
    // hyprsunset needs a moment before it answers hyprctl.
    Timer { id: warmup; interval: 500; onTriggered: n.slide(Verre.cfg.nightTemp) }
    NumberAnimation {
        id: fade
        target: n; property: "temp"
        duration: 3000
        easing.type: Easing.InOutQuad
        onFinished: {
            n.send()
            if (!n.wanted) daemon.running = false
        }
    }
    // Each step is a hyprctl call: 20 per second is smooth enough for a slow fade.
    Timer { interval: 50; repeat: true; running: fade.running; onTriggered: n.send() }
}
