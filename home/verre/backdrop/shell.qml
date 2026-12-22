//@ pragma Env QSG_TRANSIENT_IMAGES=1
//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1
// Static layers of Verre: wallpaper on every screen and the frame's exclusive zones.
// Kept out of the main shell so its animations do not redraw these windows. The simple
// animation driver gives 144 Hz transitions on the main screen; nothing else animates here.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root
    readonly property string home: Quickshell.env("HOME")
    // Same choice as the main shell (Verre.qml): home DP-2, work HDMI-A-3, else the first screen.
    readonly property var target: ["DP-2", "HDMI-A-3"].map(n => Quickshell.screens.find(s => s.name === n)).find(s => s) ?? Quickshell.screens[0]

    // Read-only view of the main shell's settings.
    FileView {
        path: root.home + "/.config/verre/settings.json"
        watchChanges: true
        onFileChanged: reload()
        JsonAdapter {
            id: cfg
            property int edge: 9
            property real speed: 1
            property string wallpaper: ""
            property string live: ""
            property string liveKind: ""
            property string liveShot: ""   // where a scene may leave a picture of itself
        }
    }
    // The picker writes "original<TAB>screen-sized copy<TAB>its screen"; empty = back to the setting.
    FileView {
        id: previewFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/verre-wallpaper-preview"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.previewLine = text().trim()
    }
    property string previewLine: ""

    // Moving wallpaper, one layer above the still. The still is its first picture, so it opens
    // like any other wallpaper and only then starts to move; browsing the picker puts it away.
    readonly property string wantedLive: previewLine || locked ? "" : cfg.live
    // Written by the main shell: nobody sees the wallpaper behind the lock.
    property bool locked: false
    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/verre-locked"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.locked = text().trim() === "1"
    }
    onWantedLiveChanged: { falls = 0; shot = false; player.running = false; start.restart() }
    Timer { id: start; interval: Math.round(1100 / Math.max(.25, cfg.speed)) + 150; onTriggered: root.play() }
    property int falls: 0
    property bool shot: false
    function play() {
        if (!wantedLive || player.running) return
        const names = Quickshell.screens.map(s => s.name)
        player.command = cfg.liveKind === "video"
            // Stops decoding when nothing of it shows or a window is full screen.
            ? ["mpvpaper", "-l", "bottom", "-p", "-a", "FULL", "-o", "no-config profile=fast no-audio loop-file=inf hwdec=auto panscan=1 no-osc no-input-default-bindings", "ALL", wantedLive]
            : ["linux-wallpaperengine", "--silent", "--fps", "60", "--layer", "bottom", ...[].concat(...names.map(n => ["--screen-root", n, "--bg", wantedLive, "--scaling", "fill"]))]
        // Asked once per scene: next time it opens on its own picture, not on the Workshop preview.
        if (cfg.liveKind === "engine" && cfg.liveShot && !shot) { shot = true; player.command = [...player.command, "--screenshot", cfg.liveShot, "--screenshot-delay", "90"] }
        player.since = Date.now()
        player.running = true
    }
    Process {
        id: player
        property real since: 0
        stderr: SplitParser { onRead: line => { if (/error|fail|cannot/i.test(line)) console.warn("wallpaper:", line) } }
        // Try again after a crash or a screen change, but not for ever: the still stays anyway.
        onExited: {
            if (Date.now() - since > 60000) root.falls = 0
            if (root.wantedLive && root.falls++ < 4) start.restart()
        }
    }
    Connections { target: Quickshell; function onScreensChanged() { if (cfg.liveKind === "engine") { player.running = false; start.restart() } } }

    // One wallpaper layer. At rest it is just the picture; the shader works during a change only.
    component Layer: Item {
        id: layer
        required property var win
        property real open: 0
        property string key: ""
        property alias picture: img
        readonly property bool opening: open > 0 && open < 1
        anchors.fill: parent
        visible: open > 0
        Image {
            id: img
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Same-sized screens share one cached pixmap, and with transient images the first
            // window to upload it frees the CPU copy: the other screen stayed black (work).
            cache: false
            sourceSize: layer.win.pixels
            visible: !layer.opening
            onStatusChanged: if (status === Image.Ready || status === Image.Error) layer.win.loaded(layer)
        }
        ShaderEffectSource { id: skin; sourceItem: layer.opening ? img : null; live: false; visible: false }
        ShaderEffect {
            anchors.fill: parent
            visible: layer.opening
            property var source: skin
            property size full: Qt.size(width, height)
            property point centre: layer.win.from
            property real open: layer.open
            property real reach: Math.hypot(Math.max(centre.x, 1 - centre.x) * width, Math.max(centre.y, 1 - centre.y) * height)
            fragmentShader: "file://" + root.home + "/.config/quickshell/verre/shaders/reveal.frag.qsb"
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: wall
            required property var modelData
            screen: modelData
            WlrLayershell.namespace: "verre-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "#000000"
            mask: Region {}
            readonly property real dpr: modelData.devicePixelRatio || 1
            readonly property size pixels: Qt.size(width * dpr, height * dpr)
            // Where the change starts: the picture chosen in the picker, else the middle.
            property point from: Qt.point(.5, .5)

            // The preview shows on the picker's screen only: decoding it for every screen
            // queued three full-size decodes per step (up to 0.7 s before the last one moved).
            // One expression per value: split across properties, "previewing" could turn true
            // before the path arrived, and the empty path's failed load swallowed the first preview.
            readonly property var wanted: {
                const [key, copy, where, x, y] = root.previewLine.split("\t")
                const on = key !== "" && (where ? modelData.name === where : modelData === root.target)
                return { previewing: on, key: on ? key : cfg.wallpaper, source: on || cfg.wallpaper ? "file://" + (on ? copy || key : cfg.wallpaper) : "", x: on && x ? +x : .5, y: on && y ? +y : .5 }
            }
            readonly property bool previewing: wanted.previewing
            readonly property string wantedKey: wanted.key
            readonly property string wantedSource: wanted.source
            onWantedSourceChanged: change()

            // Two layers take turns: the new picture opens as a circle from the centre over
            // the old one, then becomes the base for the next change.
            property int front: 0
            readonly property var layers: [layerA, layerB]
            Component.onCompleted: { layerA.key = wantedKey; layerA.picture.source = wantedSource; layerA.open = 1 }
            function change() {
                // A new pick during a transition: land the current one first.
                if (reveal.running) { reveal.stop(); finish() }
                const cur = layers[front], next = layers[1 - front]
                if (cur.picture.source == wantedSource) {
                    if (next.open === 0) next.picture.source = ""
                    return
                }
                // Only the latest pick loads: while a decode runs, the next waits for it to end.
                if (next.picture.status === Image.Loading) return
                next.open = 0
                next.z = 2; cur.z = 1
                next.key = wantedKey
                next.picture.source = wantedSource
                if (next.picture.status === Image.Ready) loaded(next)
            }
            function loaded(layer) {
                if (layer !== layers[1 - front] || layer.open > 0) return
                // A failed or outdated load must hand over to the latest pick, not drop it.
                if (layer.picture.status === Image.Error) layer.picture.source = ""
                if (layer.picture.source != wantedSource) { change(); return }
                // Same picture in a sharper copy (preview applied): swap without the effect.
                if (layer.key === layers[front].key) { finish(); return }
                from = Qt.point(wanted.x, wanted.y)
                reveal.target = layer
                reveal.duration = Math.round((previewing ? 720 : 1000) / Math.max(.25, cfg.speed))
                reveal.restart()
            }
            function finish() {
                const old = layers[front]
                layers[1 - front].open = 1
                front = 1 - front
                // Drop the covered picture so only one full-screen texture stays alive.
                old.picture.source = ""
                old.open = 0
            }
            NumberAnimation {
                id: reveal
                property: "open"; from: 0; to: 1
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.3, 0, 0.15, 1, 1, 1]
                onFinished: wall.finish()
            }

            Layer { id: layerA; win: wall }
            Layer { id: layerB; win: wall }
        }
    }

    // A set per screen object, on every screen: a closed layer surface never comes back when
    // its screen does (see the main shell), so a returning screen gets new windows.
    Variants {
        model: Quickshell.screens
        delegate: Scope {
            id: margins
            required property var modelData
            Margin { side: "left"; screen: margins.modelData; edge: cfg.edge }
            Margin { side: "right"; screen: margins.modelData; edge: cfg.edge }
            Margin { side: "top"; screen: margins.modelData; edge: cfg.edge }
            Margin { side: "bottom"; screen: margins.modelData; edge: cfg.edge }
        }
    }
}
