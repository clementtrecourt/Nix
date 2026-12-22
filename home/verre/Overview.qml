import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// Bottom drawer: every workspace as a live miniature, one row per monitor. Drag a window to
// another workspace, click to go there, middle-click to close, or type to find a window.
Item {
    id: o
    property bool active: false
    property real room: 1600               // width this drawer may take
    anchors.fill: parent

    readonly property var monitors: Hyprland.monitors.values.slice().sort((a, b) => a.x - b.x)
    readonly property var rows: monitors.map(m => {
        const spaces = Hyprland.workspaces.values.filter(w => w.monitor?.name === m.name)
        const real = spaces.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
        const tiles = real.map(w => ({ id: w.id, name: w.name, monitor: m }))
        const range = Verre.ranges[m.name]
        // One free workspace at the end to drop a window in.
        const taken = Hyprland.workspaces.values.map(w => w.id)
        let free = range ? range[0] : 1
        while (taken.includes(free)) free++
        if (!range || free <= range[1]) tiles.push({ id: free, name: String(free), monitor: m, empty: true })
        return tiles.concat(spaces.filter(w => w.id < 0 && w.name !== Sea.deep).map(w => ({ id: w.id, name: w.name, monitor: m })))
    })
    readonly property var tiles: [].concat(...rows)
    readonly property int most: Math.max(1, ...rows.map(r => r.length))
    readonly property real tileWidth: Math.min(300, (room - 44 - (most - 1) * 14) / most)
    readonly property real tileHeight: tileWidth * 9 / 16
    readonly property real wantedWidth: Math.max(520, most * tileWidth + (most - 1) * 14 + 44)
    readonly property real wantedHeight: 18 + 46 + rows.length * (tileHeight + 14) + 22

    property int current: 0
    // Miniatures cost video memory: they exist only while the drawer is on screen.
    property bool held: false
    Timer { id: release; interval: 600; onTriggered: if (!o.active) o.held = false }
    onActiveChanged: {
        if (!active) { release.restart(); return }
        held = true
        field.text = ""
        field.input.forceActiveFocus()
        Hyprland.refreshToplevels()
        current = Math.max(0, tiles.findIndex(t => t.id === Hyprland.focusedWorkspace?.id))
    }
    // Window positions are only sent on request.
    Connections {
        target: Hyprland
        enabled: o.active
        function onRawEvent(event) { if (/window|workspace|float|fullscreen/.test(event.name)) again.restart() }
    }
    Timer { id: again; interval: 60; onTriggered: Hyprland.refreshToplevels() }

    function address(t) { return t.address.startsWith("0x") ? t.address : "0x" + t.address }
    readonly property string query: field.text.trim().toLowerCase()
    readonly property var matches: query ? Hyprland.toplevels.values.filter(t => (t.title + " " + (t.wayland?.appId ?? "")).toLowerCase().includes(query)) : []
    function go(tile) {
        if (!tile) return
        if (tile.id < 0) Verre.leave('hl.dsp.workspace.toggle_special("' + tile.name.replace(/^special:/, "") + '")')
        else Verre.leave("hl.dsp.focus({ workspace = " + tile.id + " })")
    }
    function goWindow(t) { if (t.workspace?.name === Sea.deep) { Verre.stage = ""; Sea.riseNow(Sea.sunk.find(i => i.window === t)); return } Verre.leave('hl.dsp.focus({ window = "address:' + address(t) + '" })') }
    function send(t, tile) {
        const place = tile.id < 0 ? '"' + tile.name + '"' : tile.id
        Hyprland.dispatch('hl.dsp.window.move({ window = "address:' + address(t) + '", workspace = ' + place + ", follow = false })")
    }
    function tileAt(x, y) {
        for (let r = 0; r < rowsView.count; r++) {
            const row = rowsView.itemAt(r)
            for (let i = 0; i < row.view.count; i++) {
                const item = row.view.itemAt(i), p = item.mapFromItem(o, x, y)
                if (item.contains(p)) return item.modelData
            }
        }
        return null
    }

    Field {
        id: field
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 18 }
        width: 420
        hint: "Find a window, or press 1-9"
        input.Keys.onPressed: event => {
            const n = o.tiles.length
            if (event.key === Qt.Key_Escape) Verre.stage = ""
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) o.current = (o.current + 1) % n
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) o.current = (o.current + n - 1) % n
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) o.matches.length ? o.goWindow(o.matches[0]) : o.query ? 0 : o.go(o.tiles[o.current])
            else if (!field.text && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) o.go({ id: event.key - Qt.Key_0, name: "" })
            else return
            event.accepted = true
        }
    }
    Column {
        anchors { top: field.bottom; topMargin: 14; horizontalCenter: parent.horizontalCenter }
        spacing: 14
        Repeater {
            id: rowsView
            model: o.held ? o.rows : []
            delegate: Row {
                id: row
                required property var modelData
                property alias view: tilesView
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                Repeater {
                    id: tilesView
                    model: row.modelData
                    delegate: Item {
                        id: tile
                        required property var modelData
                        readonly property var monitor: modelData.monitor
                        readonly property real ratio: width / ((monitor?.width || 1920) / (monitor?.scale || 1))
                        readonly property bool here: monitor?.activeWorkspace?.id === modelData.id
                        readonly property bool picked: o.query === "" && o.tiles[o.current]?.id === modelData.id
                        property bool lifting: false
                        width: o.tileWidth; height: o.tileHeight
                        z: lifting ? 10 : 0
                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 18; color: Verre.raised
                            Image { anchors.fill: parent; source: "file://" + Verre.cfg.wallpaperThumb; fillMode: Image.PreserveAspectCrop; opacity: tile.modelData.empty ? .15 : .55; asynchronous: true; cache: false }
                        }
                        MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: o.current = o.tiles.findIndex(t => t.id === tile.modelData.id); onClicked: o.go(tile.modelData) }
                        Text {
                            anchors.centerIn: parent
                            text: tile.modelData.empty ? "+" : ""
                            color: Verre.mute; font.family: Verre.face; font.pixelSize: 30
                        }
                        Repeater {
                            model: Hyprland.toplevels.values.filter(t => t.workspace?.id === tile.modelData.id)
                            delegate: Item {
                                id: spot
                                required property var modelData
                                readonly property var info: modelData.lastIpcObject ?? ({})
                                readonly property var at: info.at ?? [0, 0]
                                readonly property var size: info.size ?? [0, 0]
                                x: Math.max(0, (at[0] - (tile.monitor?.x ?? 0)) * tile.ratio)
                                y: Math.max(0, (at[1] - (tile.monitor?.y ?? 0)) * tile.ratio)
                                width: Math.min(size[0] * tile.ratio, tile.width - x)
                                height: Math.min(size[1] * tile.ratio, tile.height - y)
                                z: grab.drag.active ? 5 : info.floating ? 1 : 0
                                Item {
                                    id: win
                                    width: parent.width; height: parent.height
                                    scale: grab.drag.active ? 1.06 : 1
                                    opacity: o.query && !o.matches.includes(spot.modelData) ? .2 : 1
                                    ClippingRectangle {
                                        anchors.fill: parent
                                        radius: 9; color: Verre.surface
                                        ScreencopyView { anchors.fill: parent; captureSource: o.held ? spot.modelData.wayland : null; live: o.active
                                            // Halved then mipmapped: text at a sixth of its size flickers otherwise.
                                            layer.enabled: true; layer.mipmap: true; layer.smooth: true
                                            layer.textureSize: Qt.size(Math.max(1, spot.size[0] / 2), Math.max(1, spot.size[1] / 2)) }
                                    }
                                    Image {
                                        readonly property string app: spot.modelData.wayland?.appId ?? ""
                                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                                        width: Math.min(26, parent.width / 3); height: width
                                        sourceSize: Qt.size(52, 52); asynchronous: true; cache: false
                                        source: Quickshell.iconPath(DesktopEntries.heuristicLookup(app)?.icon || app, true)
                                    }
                                    Rectangle {
                                        anchors.fill: parent; radius: 9; color: "transparent"
                                        border.width: 1.5; border.color: grab.containsMouse || o.matches[0] === spot.modelData ? Verre.accent : Qt.alpha(Verre.ink, .12)
                                    }
                                    MouseArea {
                                        id: grab
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                        drag.target: win
                                        drag.threshold: 6
                                        property bool moved: false
                                        drag.onActiveChanged: { if (drag.active) moved = true; tile.lifting = drag.active }
                                        onPressed: moved = false
                                        onReleased: event => {
                                            if (moved) {
                                                const p = mapToItem(o, event.x, event.y), to = o.tileAt(p.x, p.y)
                                                if (to && to.id !== tile.modelData.id) o.send(spot.modelData, to)
                                            }
                                            win.x = 0; win.y = 0
                                        }
                                        onClicked: event => {
                                            if (moved) return
                                            if (event.button === Qt.MiddleButton) spot.modelData.wayland?.close()
                                            else o.goWindow(spot.modelData)
                                        }
                                    }
                                }
                            }
                        }
                        Rectangle {
                            anchors.fill: parent; radius: 18; color: "transparent"
                            border.width: tile.here || tile.picked ? 2 : 0
                            border.color: tile.picked ? Verre.accent : Qt.alpha(Verre.accent, .45)
                        }
                        Rectangle {
                            x: 8; y: 8; width: Math.max(22, num.implicitWidth + 12); height: 22; radius: 11
                            color: tile.here ? Verre.accent : Verre.surface
                            Text { id: num; anchors.centerIn: parent; text: tile.modelData.name.replace(/^special:/, ""); color: tile.here ? Verre.surface : Verre.ink; font.family: Verre.face; font.pixelSize: 12 }
                        }
                    }
                }
            }
        }
    }
}
