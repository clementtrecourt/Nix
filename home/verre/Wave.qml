import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pipewire

// Low strip where the frame ripples with the music. Its own window, stepped by a timer at
// 30 fps: only these few rows are redrawn, and nothing runs when nothing plays.
PanelWindow {
    id: w
    required property var player
    readonly property bool wanted: Verre.cfg.wave && !Verre.playing && !!player?.isPlaying && !["overview", "music", "sound", "games"].includes(Verre.stage)
    property real level: 0
    property real phase: 0
    visible: wanted || level > .01
    color: "transparent"
    WlrLayershell.namespace: "verre-wave"
    WlrLayershell.layer: WlrLayer.Top
    exclusionMode: ExclusionMode.Ignore
    anchors { left: true; right: true; bottom: true }
    implicitHeight: Verre.cfg.edge + 14
    mask: Region {}
    PwNodePeakMonitor { id: peak; node: Pipewire.defaultAudioSink; enabled: w.wanted }
    Timer {
        interval: 33; repeat: true; running: w.visible
        onTriggered: {
            const to = w.wanted ? Math.min(1, Math.sqrt(peak.peak)) : 0
            w.level += (to - w.level) * (to > w.level ? .4 : .12)
            w.phase += .05 + w.level * .07
        }
    }
    ShaderEffect {
        anchors.fill: parent
        property color surface: Verre.surface
        property color accent: Verre.accent
        property size full: Qt.size(width, height)
        property real edge: Verre.cfg.edge
        property real inset: Verre.cfg.edge + Verre.cfg.radius
        property real level: w.level
        property real phase: w.phase
        fragmentShader: Qt.resolvedUrl("shaders/wave.frag.qsb")
    }
}
