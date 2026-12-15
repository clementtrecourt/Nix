//@ pragma Env QSG_TRANSIENT_IMAGES=1
//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1
// Static layers of Verre: wallpaper on every screen and the frame's exclusive zones.
// Kept out of the main shell so its animations do not redraw these windows. The simple
// animation driver gives 144 Hz transitions on the main screen; nothing else animates here.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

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
            property string wallpaper: root.home + "/Pictures/Wallpapers/1222.png"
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

    // One wallpaper layer: a circle that opens from the centre of its window.
    component Layer: ClippingRectangle {
        id: layer
        required property var win
        property real open: 0
        property string key: ""
        property alias picture: img
        readonly property real size: layer.win.diagonal * open
        x: (layer.win.width - size) / 2
        y: (layer.win.height - size) / 2
        width: size
        height: size
        radius: size / 2
        color: "transparent"
        visible: open > 0
        Image {
            id: img
            x: -layer.x; y: -layer.y
            width: layer.win.width; height: layer.win.height
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Same-sized screens share one cached pixmap, and with transient images the first
            // window to upload it frees the CPU copy: the other screen stayed black (work).
            cache: false
            sourceSize: layer.win.pixels
            // Settles from a slight zoom while the circle opens.
            scale: 1.06 - .06 * layer.open
            onStatusChanged: if (status === Image.Ready || status === Image.Error) layer.win.loaded(layer)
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
            readonly property real diagonal: Math.hypot(width, height)

            // The preview shows on the picker's screen only: decoding it for every screen
            // queued three full-size decodes per step (up to 0.7 s before the last one moved).
            // One expression per value: split across properties, "previewing" could turn true
            // before the path arrived, and the empty path's failed load swallowed the first preview.
            readonly property var wanted: {
                const [key, copy, where] = root.previewLine.split("\t")
                const on = key !== "" && (where ? modelData.name === where : modelData === root.target)
                return { previewing: on, key: on ? key : cfg.wallpaper, source: "file://" + (on ? copy || key : cfg.wallpaper) }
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
                reveal.target = layer
                reveal.duration = Math.round((previewing ? 520 : 900) / Math.max(.25, cfg.speed))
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
                easing.bezierCurve: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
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
