import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets

// Screenshot to the clipboard. Every screen freezes at once (GPU copy, no file), hovering a
// window outlines it and a click takes it whole, a drag takes a region, a click on the bare
// desktop takes the screen. In draw mode the chosen area stays open for arrows, boxes,
// circles, pen and highlighter before it is copied. Esc or right click cancels.
Scope {
    id: shot
    // "" idle · "pick" choosing the area · "draw" annotating it · "taking" grabbing the result
    property string phase: ""
    property bool annotate: false
    property string owner: ""          // screen being annotated
    function start(draw) {
        if (phase) return
        annotate = draw
        owner = ""
        Hyprland.refreshToplevels()
        Hyprland.refreshMonitors()
        phase = "pick"
    }
    function close() { phase = "" }

    Variants {
        model: shot.phase ? Quickshell.screens : []
        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            color: "transparent"
            WlrLayershell.namespace: "verre-shot"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (shot.phase === "draw" ? shot.owner === modelData.name : Hyprland.focusedMonitor?.name === modelData.name)
                ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            readonly property real dpr: modelData.devicePixelRatio || 1
            readonly property var mon: Hyprland.monitorFor(modelData)?.lastIpcObject ?? null
            readonly property bool drawing: shot.phase === "draw" && shot.owner === modelData.name

            // Windows on this screen's visible workspaces, top-most first (floating, then most
            // recently focused), in this screen's coordinates.
            readonly property var windows: {
                if (!mon) return []
                const shown = [mon.activeWorkspace?.id, mon.specialWorkspace?.id].filter(id => id)
                return Hyprland.toplevels.values.map(t => t.lastIpcObject)
                    .filter(o => o && o.at && o.size && !o.hidden && shown.includes(o.workspace?.id))
                    .map(o => ({ x: o.at[0] - mon.x, y: o.at[1] - mon.y, w: o.size[0], h: o.size[1], floating: o.floating ? 1 : 0, rank: o.focusHistoryID }))
                    .filter(r => r.x < width && r.y < height && r.x + r.w > 0 && r.y + r.h > 0)
                    .sort((a, b) => (b.floating - a.floating) || (a.rank - b.rank))
            }
            function windowAt(x, y) { return windows.find(r => x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h) ?? null }
            function clamp(r) {
                const x = Math.max(0, r.x), y = Math.max(0, r.y)
                return { x, y, w: Math.min(width, r.x + r.w) - x, h: Math.min(height, r.y + r.h) - y }
            }

            property point origin
            property bool dragging: false
            property var hovered: null
            property var chosen: null           // area kept for drawing
            readonly property var whole: ({ x: 0, y: 0, w: width, h: height })
            readonly property var dragRect: ({
                x: Math.min(origin.x, area.mouseX), y: Math.min(origin.y, area.mouseY),
                w: Math.abs(area.mouseX - origin.x), h: Math.abs(area.mouseY - origin.y)
            })
            readonly property var target: shot.phase === "draw" ? (drawing ? chosen : { x: 0, y: 0, w: 0, h: 0 })
                : dragging ? dragRect : hovered ?? whole

            // Annotation state.
            property var marks: []
            property var live: null
            property string tool: "arrow"
            property color ink: Verre.accent
            readonly property var inks: [Verre.accent, "#ff5f57", "#ffd60a", "#ffffff"]

            function choose(r) {
                r = clamp(r)
                if (r.w < 2 || r.h < 2) return
                if (shot.annotate) { chosen = r; shot.owner = modelData.name; shot.phase = "draw"; return }
                take(r, false)
            }
            // Grab the frozen area with its marks at device pixels; closing waits for the grab,
            // since closing destroys the frozen frame.
            function take(r, keep) {
                chosen = r
                shot.phase = "taking"
                const file = Quickshell.env("XDG_RUNTIME_DIR") + "/verre-shot-" + Date.now() + ".png"
                sheet.grabToImage(result => {
                    result.saveToFile(file)
                    Verre.act([keep ? "keepfile" : "copyfile", file, "kept"])
                    Sea.glimpse(file, modelData.name, Qt.rect(r.x, r.y, r.w, r.h))
                    Verre.say(keep ? "Screenshot copied and saved" : "Screenshot copied")
                    shot.close()
                }, Qt.size(Math.round(r.w * dpr), Math.round(r.h * dpr)))
            }
            function undo() { marks = marks.slice(0, -1) }

            Item {
                id: page
                anchors.fill: parent
                // Shown only once the copy has a frame: until then the window is fully
                // transparent, so the capture is the real screen and not this overlay.
                opacity: frozen.hasContent ? 1 : 0
                focus: true
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    if (event.key === Qt.Key_Escape) shot.close()
                    else if (win.drawing && ctrl && event.key === Qt.Key_Z) win.undo()
                    else if (win.drawing && ctrl && event.key === Qt.Key_S) win.take(win.chosen, true)
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || (ctrl && event.key === Qt.Key_C))
                        win.drawing ? win.take(win.chosen, false) : win.choose(win.whole)
                    else if (win.drawing && !ctrl) {
                        const keys = { [Qt.Key_A]: "arrow", [Qt.Key_R]: "rect", [Qt.Key_E]: "circle", [Qt.Key_P]: "pen", [Qt.Key_H]: "marker" }
                        if (keys[event.key]) win.tool = keys[event.key]
                        else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_4) win.ink = win.inks[event.key - Qt.Key_1]
                        else return
                    } else return
                    event.accepted = true
                }

                ScreencopyView {
                    id: frozen
                    anchors.fill: parent
                    captureSource: win.screen
                    live: false
                }

                // Dim everything but the target.
                Item {
                    id: hole
                    x: win.target.x; y: win.target.y; width: win.target.w; height: win.target.h
                    readonly property bool still: win.dragging || shot.phase !== "pick"
                    Behavior on x { enabled: !hole.still; NumberAnimation { duration: Verre.ms(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                    Behavior on y { enabled: !hole.still; NumberAnimation { duration: Verre.ms(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                    Behavior on width { enabled: !hole.still; NumberAnimation { duration: Verre.ms(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                    Behavior on height { enabled: !hole.still; NumberAnimation { duration: Verre.ms(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                }
                readonly property color shade: Qt.alpha(Verre.surface, .55)
                Rectangle { color: page.shade; x: 0; y: 0; width: parent.width; height: Math.max(0, hole.y) }
                Rectangle { color: page.shade; x: 0; y: hole.y + hole.height; width: parent.width; height: Math.max(0, parent.height - hole.y - hole.height) }
                Rectangle { color: page.shade; x: 0; y: hole.y; width: Math.max(0, hole.x); height: hole.height }
                Rectangle { color: page.shade; x: hole.x + hole.width; y: hole.y; width: Math.max(0, parent.width - hole.x - hole.width); height: hole.height }

                // The picture that gets copied: the frozen area plus the marks drawn on it.
                Item {
                    id: sheet
                    visible: win.drawing || shot.phase === "taking"
                    x: win.chosen ? win.chosen.x : 0; y: win.chosen ? win.chosen.y : 0
                    width: win.chosen ? win.chosen.w : 0; height: win.chosen ? win.chosen.h : 0
                    clip: true
                    ShaderEffectSource {
                        anchors.fill: parent
                        sourceItem: frozen
                        sourceRect: Qt.rect(sheet.x, sheet.y, sheet.width, sheet.height)
                        textureSize: Qt.size(Math.max(1, sheet.width * win.dpr), Math.max(1, sheet.height * win.dpr))
                    }
                    Item {
                        x: -sheet.x; y: -sheet.y; width: win.width; height: win.height
                        Repeater { model: win.marks; delegate: Mark { required property var modelData; s: modelData } }
                        Mark { s: win.live }
                    }
                }

                Rectangle {
                    visible: hole.width > 0 && shot.phase !== "taking"
                    x: hole.x - 1; y: hole.y - 1; width: hole.width + 2; height: hole.height + 2
                    color: "transparent"
                    border.width: 2
                    border.color: Verre.accent
                    radius: win.dragging || !win.hovered || shot.phase !== "pick" ? 2 : 20
                }
                // A loupe while choosing by hand: which pixel is the edge.
                Item {
                    id: loupe
                    readonly property real zoom: 8
                    readonly property int cells: 17
                    visible: shot.phase === "pick" && win.dragging
                    width: 136; height: 136
                    x: area.mouseX + 28 + width > parent.width ? area.mouseX - width - 28 : area.mouseX + 28
                    y: area.mouseY + 28 + height > parent.height ? area.mouseY - height - 28 : area.mouseY + 28
                    z: 5
                    ClippingRectangle {
                        anchors.fill: parent; radius: width / 2; color: Verre.surface
                        ShaderEffectSource {
                            anchors.fill: parent; smooth: false
                            sourceItem: loupe.visible ? frozen : null
                            sourceRect: Qt.rect(Math.floor(area.mouseX) - 8, Math.floor(area.mouseY) - 8, loupe.cells, loupe.cells)
                            textureSize: Qt.size(loupe.cells, loupe.cells)
                        }
                        Rectangle { anchors.centerIn: parent; width: loupe.zoom; height: loupe.zoom; color: "transparent"; border.color: Verre.ink }
                    }
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: 2; border.color: Verre.accent }
                }

                Rectangle {
                    // Size in real pixels, under the target (above it when it touches the bottom).
                    visible: shot.phase === "pick"
                    readonly property bool below: hole.y + hole.height + 44 < parent.height
                    x: Math.max(8, Math.min(parent.width - width - 8, hole.x + (hole.width - width) / 2))
                    y: below ? hole.y + hole.height + 10 : Math.max(8, hole.y - height - 10)
                    width: size.implicitWidth + 24; height: 30; radius: 15
                    color: Verre.surface
                    Text {
                        id: size
                        anchors.centerIn: parent
                        text: Math.round(hole.width * win.dpr) + " × " + Math.round(hole.height * win.dpr)
                        color: Verre.ink; font.family: Verre.face; font.pixelSize: 13
                    }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: shot.phase === "pick" || win.drawing
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.CrossCursor
                    onPositionChanged: mouse => {
                        if (win.drawing) {
                            if (!win.live) return
                            const p = Qt.point(mouse.x, mouse.y)
                            const pts = win.live.tool === "pen" ? [...win.live.points, p] : [win.live.points[0], p]
                            win.live = Object.assign({}, win.live, { points: pts })
                            return
                        }
                        if (pressed && !win.dragging && Math.hypot(mouse.x - win.origin.x, mouse.y - win.origin.y) > 4) win.dragging = true
                        if (!pressed) win.hovered = win.windowAt(mouse.x, mouse.y)
                    }
                    onPressed: mouse => {
                        if (mouse.button === Qt.RightButton) { shot.close(); return }
                        if (win.drawing) {
                            // The highlighter is a wide, see-through pen.
                            const marker = win.tool === "marker"
                            win.live = { tool: marker ? "pen" : win.tool, color: marker ? Qt.alpha(win.ink, .38) : win.ink,
                                         width: marker ? 18 : 4, points: [Qt.point(mouse.x, mouse.y)] }
                            return
                        }
                        win.origin = Qt.point(mouse.x, mouse.y)
                    }
                    onReleased: mouse => {
                        if (mouse.button !== Qt.LeftButton) return
                        if (win.drawing) {
                            if (win.live && win.live.points.length > 1) win.marks = [...win.marks, win.live]
                            win.live = null
                            return
                        }
                        win.choose(win.dragging ? win.dragRect : win.windowAt(mouse.x, mouse.y) ?? win.whole)
                        win.dragging = false
                    }
                }

                // Toolbar under the area (above it, or inside, when there is no room).
                Rectangle {
                    id: bar
                    visible: win.drawing
                    readonly property real room: parent.height - (hole.y + hole.height)
                    x: Math.max(8, Math.min(parent.width - width - 8, hole.x + (hole.width - width) / 2))
                    y: room > height + 24 ? hole.y + hole.height + 14 : hole.y > height + 24 ? hole.y - height - 14 : hole.y + hole.height - height - 14
                    width: row.implicitWidth + 20; height: 56; radius: 28
                    color: Verre.surface
                    MouseArea { anchors.fill: parent }    // keeps clicks on the bar out of the drawing
                    Row {
                        id: row
                        anchors.centerIn: parent
                        spacing: 4
                        Repeater {
                            model: [["arrow", "arrow_outward"], ["rect", "crop_square"], ["circle", "circle"], ["pen", "draw"], ["marker", "ink_highlighter"]]
                            delegate: MouseArea {
                                required property var modelData
                                readonly property bool on: win.tool === modelData[0]
                                width: 44; height: 44
                                onClicked: win.tool = modelData[0]
                                Rectangle { anchors.fill: parent; radius: 22; color: parent.on ? Qt.alpha(Verre.accent, .22) : "transparent" }
                                Text { anchors.centerIn: parent; text: parent.modelData[1]; font.family: Verre.icons; font.pixelSize: 22; color: parent.on ? Verre.accent : Verre.ink }
                            }
                        }
                        Rectangle { width: 1; height: 28; anchors.verticalCenter: parent.verticalCenter; color: Verre.raised }
                        Repeater {
                            model: win.inks
                            delegate: MouseArea {
                                required property color modelData
                                width: 32; height: 44
                                onClicked: win.ink = modelData
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: Qt.colorEqual(win.ink, parent.modelData) ? 22 : 16; height: width; radius: width / 2
                                    color: parent.modelData
                                    border.width: Qt.colorEqual(win.ink, parent.modelData) ? 2 : 0
                                    border.color: Verre.ink
                                }
                            }
                        }
                        Rectangle { width: 1; height: 28; anchors.verticalCenter: parent.verticalCenter; color: Verre.raised }
                        Repeater {
                            model: [["undo", () => win.undo()], ["download", () => win.take(win.chosen, true)], ["content_copy", () => win.take(win.chosen, false)]]
                            delegate: MouseArea {
                                required property var modelData
                                required property int index
                                readonly property bool main: index === 2
                                width: 44; height: 44
                                onClicked: modelData[1]()
                                Rectangle { anchors.fill: parent; radius: 22; color: parent.main ? Verre.accent : "transparent" }
                                Text { anchors.centerIn: parent; text: parent.modelData[0]; font.family: Verre.icons; font.pixelSize: 22; color: parent.main ? Verre.surface : Verre.ink }
                            }
                        }
                    }
                }
            }
        }
    }
}
