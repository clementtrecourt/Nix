import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Top drawer: pictures from ~/Pictures/Wallpapers, and a Live section with videos and everything
// Wallpaper Engine has. Ctrl+Tab switches; a click applies.
Item {
    id: w
    property bool active: false
    // Screen showing the picker: sizes the copies and receives the preview.
    required property var output
    anchors.fill: parent
    property var items: []
    property bool live: false
    // As tall as its rows, up to four.
    readonly property real wanted: 18 + 46 + 14 + Math.max(1, Math.min(4, Math.ceil(shown.length / 5))) * grid.cellHeight + 14
    property var moving: ({ engine: null, steam: false, items: [] })
    readonly property string size: Math.round(w.output.width * (w.output.devicePixelRatio || 1)) + "x" + Math.round(w.output.height * (w.output.devicePixelRatio || 1))
    function isOn(i) { return i.live ? i.live === Verre.cfg.live : !Verre.cfg.live && i.path === Verre.cfg.wallpaper }
    Process {
        id: scout
        command: ["python3", Verre.control, "moving", w.size]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = JSON.parse(text || "{}")
                // Same list again: leave the grid and its selection alone.
                if (next.items && JSON.stringify(next) !== JSON.stringify(w.moving)) {
                    const keep = w.shown[grid.currentIndex]?.live
                    w.moving = next
                    if (w.live) grid.currentIndex = Math.max(0, w.shown.findIndex(i => keep ? i.live === keep : w.isOn(i)))
                }
            }
        }
    }
    // A wallpaper subscribed to on the Workshop appears while the section is open.
    Timer { interval: 4000; repeat: true; running: w.active && w.live; onTriggered: scout.running = true }
    function show(section) {
        live = section
        grid.currentIndex = Math.max(0, shown.findIndex(isOn))
        grid.positionViewAtIndex(grid.currentIndex, GridView.Center)
        browse.restart()
    }
    // Thumbnails stay in GPU memory while delegates live; drop them once the drawer has slid away.
    property bool held: false
    // The opening itself moves the grid under the pointer.
    property bool settled: false
    Timer { id: calm; interval: Verre.ms(560) + 80; onTriggered: w.settled = true }
    Timer { id: release; interval: 1000; onTriggered: if (!w.active) w.held = false }
    onActiveChanged: if (active) {
        held = true
        settled = false; calm.restart()
        field.text = ""
        field.input.forceActiveFocus()
        reader.running = true
        scout.running = true
        live = Verre.cfg.live !== ""
    } else {
        release.restart()
        unpreview.restart()
    }

    Process {
        id: reader
        command: ["python3", Verre.control, "walls", w.size]
        stdout: StdioCollector {
            onStreamFinished: {
                w.items = JSON.parse(text || "[]")
                // Settings from before thumbnails were stored: fill in the current one.
                const current = w.items.find(i => i.path === Verre.cfg.wallpaper)
                if (current && !Verre.cfg.wallpaperThumb) Verre.cfg.wallpaperThumb = current.thumb
                if (!w.live) grid.currentIndex = Math.max(0, w.shown.findIndex(w.isOn))
                grid.positionViewAtIndex(grid.currentIndex, GridView.Center)
            }
        }
    }
    readonly property var shown: {
        const q = field.text.toLowerCase(), items = w.live ? w.moving.items : w.items
        return q ? items.filter(i => i.name.toLowerCase().includes(q)) : items
    }
    // The picture under the cursor shows as the wallpaper right away; Enter or a click keeps it,
    // closing the drawer without choosing goes back.
    function pick(item) {
        if (!item) return
        if (!isOn(item)) Verre.cfg.before = { wallpaper: Verre.cfg.wallpaper, wallpaperThumb: Verre.cfg.wallpaperThumb, live: Verre.cfg.live, liveKind: Verre.cfg.liveKind }
        Verre.cfg.wallpaper = item.live ? item.still : item.path
        Verre.cfg.liveKind = item.live ? item.kind : ""
        Verre.cfg.liveShot = item.live && !item.ready ? item.shot : ""
        Verre.cfg.live = item.live || ""
        Verre.cfg.wallpaperThumb = item.thumb
        // Written now, not debounced: the backdrop must see it before the preview is cleared.
        Verre.saveNow()
        Verre.stage = ""
    }
    Timer {
        id: browse
        interval: 60
        onTriggered: {
            const item = w.shown[grid.currentIndex]
            if (w.active && item) {
                const at = grid.currentItem?.mapToItem(null, grid.cellWidth / 2, grid.cellHeight / 2) ?? Qt.point(w.output.width / 2, 0)
                Verre.preview(w.isOn(item) ? null : item.live ? { path: item.still, screen: item.still, thumb: item.thumb } : item, w.output.name, at.x / w.output.width, at.y / w.output.height)
            }
        }
    }
    // Cleared a moment after closing, once the backdrop has read a just-saved choice.
    Timer { id: unpreview; interval: 300; onTriggered: if (!w.active) Verre.preview(null) }

    Field {
        id: field
        anchors { left: parent.left; top: parent.top; margins: 18 }
        width: 340
        hint: w.live ? "Live wallpapers" : "Wallpapers"
        icon: "wallpaper"
        input.onTextChanged: grid.currentIndex = 0
        input.Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) Verre.stage = ""
            else if (event.key === Qt.Key_Tab && event.modifiers & Qt.ControlModifier) w.show(!w.live)
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) grid.moveCurrentIndexRight()
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) grid.moveCurrentIndexLeft()
            else if (event.key === Qt.Key_Down) grid.moveCurrentIndexDown()
            else if (event.key === Qt.Key_Up) grid.moveCurrentIndexUp()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) w.pick(w.shown[grid.currentIndex])
            else return
            event.accepted = true
        }
    }
    // Two sections; the bead slides under the open one.
    Rectangle {
        id: tabs
        anchors { left: field.right; leftMargin: 14; verticalCenter: field.verticalCenter }
        width: 232; height: 46; radius: 23; color: Verre.raised
        Rectangle {
            x: w.live ? parent.width / 2 : 4; y: 4; width: parent.width / 2 - 4; height: 38; radius: 19; color: Verre.accent
            Behavior on x { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
        }
        Row {
            Repeater {
                model: [{ name: "Pictures", icon: "image" }, { name: "Live", icon: "animated_images" }]
                delegate: MouseArea {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property bool on: w.live === (index === 1)
                    width: tabs.width / 2; height: 46
                    onClicked: w.show(index === 1)
                    Row {
                        anchors.centerIn: parent; spacing: 7
                        Text { anchors.verticalCenter: parent.verticalCenter; text: tab.modelData.icon; font.family: Verre.icons; font.pixelSize: 19; color: tab.on ? Verre.surface : Verre.accent }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: tab.modelData.name; font.family: Verre.face; font.pixelSize: 14; color: tab.on ? Verre.surface : Verre.ink }
                    }
                }
            }
        }
    }
    Row {
        anchors { right: parent.right; verticalCenter: field.verticalCenter; rightMargin: 18 }
        spacing: 8
        Pill {
            visible: w.live
            size: 46; icon: "storefront"
            text: w.moving.engine ? "Workshop" : "Get Wallpaper Engine"
            // Without Steam the link opens in the browser.
            onClicked: {
                const web = w.moving.engine ? "https://steamcommunity.com/app/431960/workshop/" : "https://store.steampowered.com/app/431960/"
                Verre.launch(["xdg-open", w.moving.steam && w.moving.engine ? "steam://url/SteamWorkshopPage/431960" : web])
                Verre.stage = ""
            }
        }
        Pill {
            visible: !!Verre.cfg.before.wallpaper
            size: 46; icon: "undo"; text: "Previous"
            onClicked: {
                const back = Verre.cfg.before, now = { wallpaper: Verre.cfg.wallpaper, wallpaperThumb: Verre.cfg.wallpaperThumb, live: Verre.cfg.live, liveKind: Verre.cfg.liveKind }
                Verre.cfg.live = ""
                for (const k in back) Verre.cfg[k] = back[k]
                Verre.cfg.before = now
                Verre.saveNow()
            }
        }
        Pill { size: 46; icon: "shuffle"; text: "Shuffle"; onClicked: { const from = w.live ? w.moving.items : w.items; if (from.length) w.pick(from[Math.floor(Math.random() * from.length)]) } }
    }
    GridView {
        id: grid
        onCurrentIndexChanged: browse.restart()
        anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; margins: 18; topMargin: 14 }
        cellWidth: width / 5
        cellHeight: cellWidth * 9 / 16 + 8
        model: w.held ? w.shown : []
        clip: true
        highlightFollowsCurrentItem: true
        delegate: MouseArea {
            id: cell
            required property var modelData
            required property int index
            readonly property bool focused: GridView.isCurrentItem
            width: grid.cellWidth
            height: grid.cellHeight
            hoverEnabled: true
            // Not on entering: the grid sliding under a still pointer chose for you.
            onPositionChanged: if (w.settled) grid.currentIndex = index
            onClicked: { grid.currentIndex = index; w.pick(modelData) }
            Rectangle {
                anchors { fill: parent; margins: 5 }
                radius: 16
                color: "transparent"
                border.width: 2
                // Follows the selection, which is also what the screen is previewing.
                border.color: cell.focused ? Verre.accent : "transparent"
                scale: cell.focused ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                ClippingRectangle {
                    anchors { fill: parent; margins: 4 }
                    radius: 12
                    color: Verre.raised
                    Image {
                        anchors.fill: parent
                        source: "file://" + cell.modelData.thumb
                        sourceSize.width: 400
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                    }
                    // Workshop previews are often animated: the picked one plays.
                    AnimatedImage {
                        anchors.fill: parent
                        visible: status === AnimatedImage.Ready
                        source: cell.focused && w.active && /\.gif$/i.test(cell.modelData.preview ?? "") ? "file://" + cell.modelData.preview : ""
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                    }
                    Rectangle {
                        visible: !!cell.modelData.live && (cell.focused || w.isOn(cell.modelData))
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 30; color: "#a0000000"
                        Text {
                            anchors { left: parent.left; right: parent.right; margins: 10; verticalCenter: parent.verticalCenter }
                            elide: Text.ElideRight; textFormat: Text.PlainText
                            text: (w.isOn(cell.modelData) ? "● " : "") + cell.modelData.name
                            color: Verre.ink; font.family: Verre.face; font.pixelSize: 12
                        }
                    }
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: grid.count === 0
            text: (w.live ? scout : reader).running ? "Making thumbnails…" : w.live ? "Put videos in ~/Pictures/Wallpapers, or subscribe on the Workshop" : "No wallpaper found"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }
}
