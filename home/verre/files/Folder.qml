import QtQuick
import QtQuick.Controls

// One folder on show: as tiles, as a list or by weight. Knows what is chosen; decides nothing.
Item {
    id: f
    property string path: ""
    property var items: []
    property bool loaded: false
    property bool writable: false
    property real free: 0
    property string problem: ""
    property var marks: ({})
    property string mode: "tiles"        // tiles | list | weight
    property string sort: "name"         // name | time | size | kind
    property bool down: false            // largest or latest first
    property string words: ""
    property bool active: false
    property real zoom: 1
    // A folder of pictures is a gallery; a wide window has room for somewhat larger tiles.
    readonly property bool gallery: { const n = items.filter(i => i.kind === "picture" || i.kind === "video").length; return n > 3 && n >= .6 * items.length }
    readonly property real tile: zoom * (gallery ? 1.55 : width > 1200 ? 1.15 : 1)
    property var window: null            // Files.qml
    property string windowKey: ""

    // Only what a program asked for: a pattern for names, or folders alone.
    property var sieve: null
    property bool dirsOnly: false
    readonly property var rows: {
        const w = words.toLowerCase().split(/\s+/).filter(x => x)
        const items = dirsOnly || sieve ? f.items.filter(i => i.dir || (!dirsOnly && sieve.test(i.name))) : f.items
        const kept = w.length ? items.filter(i => { const n = i.name.toLowerCase(); return w.every(x => n.includes(x)) }) : items.slice()
        const by = { name: (a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }), time: (a, b) => b.time - a.time, size: (a, b) => b.size - a.size, kind: (a, b) => a.kind.localeCompare(b.kind) }
        const first = by[sort], sign = down ? -1 : 1, start = x => w.length && x.name.toLowerCase().startsWith(w[0]) ? 0 : 1
        return kept.sort((a, b) => start(a) - start(b) || b.dir - a.dir || sign * first(a, b) || by.name(a, b))
    }
    // Runs under the arrow keys, but is simply there when the folder itself changed.
    property bool still: true
    Timer { id: calm; interval: 60; onTriggered: f.still = false }
    onRowsChanged: {
        still = true; calm.restart()
        // The choice stays on its file when the folder changes around it.
        const i = held ? rows.findIndex(r => r.path === held) : -1
        at = i >= 0 ? i : Math.max(0, Math.min(at, rows.length - 1))
        // Whatever the search brings up first is the choice, and stays it once the search is over.
        if (words && rows.length) { at = 0; held = rows[0].path }
    }
    property int at: 0
    property string held: ""
    readonly property var here: rows[at] ?? null
    property var picked: ({})            // path -> true
    readonly property int count: Object.keys(picked).length
    property int anchor: 0
    // What an order is about: the picked ones, else the one under the cursor.
    function subjects() { return count ? rows.filter(r => picked[r.path]) : here ? [here] : [] }

    function go(i, extend) {
        if (!rows.length) return
        const to = Math.max(0, Math.min(rows.length - 1, i))
        if (extend) { const next = {}; for (let k = Math.min(anchor, to); k <= Math.max(anchor, to); k++) next[rows[k].path] = true; picked = next }
        else { anchor = to; if (count) picked = ({}) }
        at = to; held = rows[to].path
        view?.positionViewAtIndex(to, GridView.Contain)
    }
    function flip(i) { const next = Object.assign({}, picked), p = rows[i].path; if (!count && here && i !== at) next[here.path] = true; if (next[p]) delete next[p]; else next[p] = true; picked = next; at = i; anchor = i; held = p }
    function all() { const next = {}; for (const r of rows) next[r.path] = true; picked = next }
    function choose(paths) {
        const i = rows.findIndex(r => r.path === paths[0])
        if (i < 0) { held = paths[0] ?? ""; return }
        go(i)
        if (paths.length > 1) { const next = {}; for (const p of paths) next[p] = true; picked = next }
    }
    readonly property int across: mode === "tiles" ? grid.columns : 1
    function step(dx, dy, extend) {
        if (mode === "weight") {        // from the largest to the smallest
            const paths = balls.laid.map(l => l.item.path).filter(x => x), i = paths.indexOf(held)
            const to = rows.findIndex(r => r.path === paths[Math.max(0, Math.min(paths.length - 1, i + dx + dy))])
            return to < 0 ? undefined : go(to, false)
        }
        go(at + dx + dy * across, extend)
    }
    readonly property int page: Math.max(1, Math.floor(height / (mode === "tiles" ? grid.cellHeight : 42)) - 1) * across
    // Narrower, wider or drawn otherwise, the one under the cursor stays in sight.
    onAcrossChanged: seen.restart()
    onHeightChanged: seen.restart()
    onModeChanged: seen.restart()
    Timer { id: seen; interval: 30; onTriggered: f.view?.positionViewAtIndex(f.at, GridView.Contain) }
    readonly property var view: mode === "tiles" ? grid : mode === "list" ? list : null
    // Middle of a tile, for the drop that opens out of it.
    function spot(path) {
        const i = rows.findIndex(r => r.path === path), d = i < 0 ? null : mode === "weight" ? balls.ball(path) : view.itemAtIndex(i)
        return d ? d.mapToItem(f, d.width / 2, mode === "tiles" ? d.height * .4 : d.height / 2) : null
    }
    signal opened(var item)
    signal asked(var item, real x, real y)
    signal dropped(var urls, string into, bool copy)

    // Shared by both views: press, double press, drag out, drop in.
    component Grip: MouseArea {
        id: grip
        required property int row
        readonly property var item: f.rows[row]
        property real px: 0
        property real py: 0
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: e => {
            px = e.x; py = e.y
            if (e.button === Qt.RightButton) { if (!f.picked[item.path]) f.go(row); const p = mapToItem(f, e.x, e.y); f.asked(item, p.x, p.y) }
            else if (e.button === Qt.MiddleButton) { if (item.dir) f.window.another(item.path) }
            else if (e.modifiers & Qt.ControlModifier) f.flip(row)
            else if (e.modifiers & Qt.ShiftModifier) f.go(row, true)
            else if (!f.picked[item.path]) f.go(row)
        }
        onReleased: e => { if (e.button === Qt.LeftButton && !(e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) && f.count && !f.window.carrying) f.go(row) }
        onDoubleClicked: e => { if (e.button === Qt.LeftButton && !(e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) f.opened(item) }
        onPositionChanged: e => { if (pressedButtons & Qt.LeftButton && Math.hypot(e.x - px, e.y - py) > 12 && !f.window.carrying) f.window.carry(f.subjects()) }
        DropArea {
            id: hole
            anchors.fill: parent
            enabled: !!grip.item?.dir && f.path !== "trash:"
            keys: ["text/uri-list"]
            onDropped: drop => { f.dropped(drop.urls, grip.item.path, drop.proposedAction === Qt.CopyAction && !f.window.carrying); drop.accept() }
            // Held over a folder long enough, it opens.
            Timer { running: hole.containsDrag; interval: 1100; onTriggered: f.opened(grip.item) }
        }
        readonly property bool taking: hole.containsDrag
    }
    component Ring: Rectangle {
        property bool on: false
        property bool taking: false
        radius: 18
        color: Qt.alpha(Verre.accent, taking ? .30 : .16)
        border { width: taking ? 2 : 1; color: Qt.alpha(Verre.accent, taking ? .9 : .45) }
        opacity: on || taking ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Verre.ms(120) } }
    }
    component Mark: Rectangle {
        property string mark: ""
        visible: mark !== ""
        width: 9; height: 9; radius: 5
        color: mark === "?" ? "transparent" : Verre.accent
        border { width: 1.5; color: Verre.accent }
    }
    component Thumb: ScrollBar {
        id: bar
        visible: size < .999; width: 10; minimumSize: .06
        contentItem: Rectangle { radius: 4; color: Verre.accent; opacity: bar.pressed ? .9 : bar.active ? .5 : .16; Behavior on opacity { NumberAnimation { duration: 200 } } }
    }

    // Empty room: a press lets go of everything, a drag draws a net.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: e => {
            if (e.button === Qt.RightButton) { f.picked = ({}); f.asked(null, e.x, e.y); return }
            f.picked = ({})
            net.x0 = e.x; net.y0 = e.y + (f.view?.contentY ?? 0); net.x1 = net.x0; net.y1 = net.y0; net.on = f.mode !== "weight"
        }
        onPositionChanged: e => { if (net.on) { net.x1 = e.x; net.y1 = e.y + (f.view?.contentY ?? 0); net.take() } }
        onReleased: net.on = false
    }
    DropArea { anchors.fill: parent; enabled: f.writable; keys: ["text/uri-list"]; onDropped: drop => { f.dropped(drop.urls, f.path, drop.proposedAction === Qt.CopyAction && !f.window.carrying); drop.accept() } }

    GridView {
        id: grid
        readonly property int columns: Math.max(1, Math.floor((width - 4) / (150 * f.tile)))
        visible: f.mode === "tiles"
        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
        topMargin: 14; bottomMargin: 20
        acceptedButtons: Qt.NoButton
        cellWidth: Math.floor((width - 4) / columns); cellHeight: 112 * f.tile + 58
        model: visible ? f.rows.length : 0
        cacheBuffer: 400
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Thumb { parent: grid.parent; anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 4 } }
        delegate: Item {
            id: cell
            required property int index
            readonly property var item: f.rows[index]
            width: grid.cellWidth; height: grid.cellHeight
            opacity: f.window.leaving[item?.path] ? .4 : 1
            Ring { anchors { fill: parent; margins: 3 } on: !!f.picked[cell.item?.path]; taking: grip.taking }
            Tile {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
                width: parent.width - 30; height: 112 * f.tile - 8
                item: cell.item ?? null
                hot: grip.containsMouse; chosen: f.active && f.at === cell.index
                scale: grip.pressed ? .96 : 1
                Behavior on scale { NumberAnimation { duration: Verre.ms(200); easing.type: Easing.OutBack } }
            }
            Text {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; bottomMargin: 8 }
                height: 34; horizontalAlignment: Text.AlignHCenter
                text: cell.item?.name ?? ""; textFormat: Text.PlainText
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideRight
                color: f.at === cell.index && f.active || f.picked[cell.item?.path] ? Verre.ink : Qt.alpha(Verre.ink, .80)
                font.family: Verre.face; font.pixelSize: 13
            }
            Mark { anchors { right: parent.right; top: parent.top; margins: 14 } mark: f.marks[cell.item?.name] ?? "" }
            Grip { id: grip; anchors.fill: parent; row: cell.index }
        }
        // A drop of light that runs to the one under the cursor.
        // The view goes back to the first one by itself when what it holds changes.
        onCountChanged: currentIndex = Qt.binding(() => f.at)
        highlightFollowsCurrentItem: false
        currentIndex: f.at
        highlight: Rectangle {
            z: -1
            visible: f.active && !!grid.currentItem
            x: (grid.currentItem?.x ?? 0) + 3; y: (grid.currentItem?.y ?? 0) + 3
            width: grid.cellWidth - 6; height: grid.cellHeight - 6; radius: 18
            color: Qt.alpha(Verre.accent, .10); border { width: 1; color: Qt.alpha(Verre.accent, .55) }
            Behavior on x { enabled: f.active && !f.still; SpringAnimation { spring: 6; damping: .42; mass: .6 } }
            Behavior on y { enabled: f.active && !f.still; SpringAnimation { spring: 6; damping: .42; mass: .6 } }
        }
    }

    ListView {
        id: list
        visible: f.mode === "list"
        anchors { fill: parent; leftMargin: 14; rightMargin: 18; topMargin: 40 }
        bottomMargin: 20
        acceptedButtons: Qt.NoButton
        model: visible ? f.rows.length : 0
        cacheBuffer: 400
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Thumb { parent: list.parent; anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 4; topMargin: 40 } }
        delegate: Item {
            id: line
            required property int index
            readonly property var item: f.rows[index]
            width: list.width; height: 42
            opacity: f.window.leaving[item?.path] ? .4 : 1
            Ring { anchors { fill: parent; margins: 1 } radius: 13; on: !!f.picked[line.item?.path]; taking: hand.taking }
            Rectangle { anchors { fill: parent; margins: 1 } radius: 13; color: Qt.alpha(Verre.accent, .07); visible: hand.containsMouse }
            Tile { x: 8; y: 4; width: 42; height: 34; item: line.item ?? null; glyphSize: 17; hot: false }
            Text {
                id: label
                anchors { left: parent.left; leftMargin: 62; right: cols.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                text: line.item?.name ?? ""; textFormat: Text.PlainText; elide: Text.ElideMiddle
                color: Verre.ink; font.family: Verre.face; font.pixelSize: 14
            }
            Row {
                id: cols
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                Mark { anchors.verticalCenter: parent.verticalCenter; mark: f.marks[line.item?.name] ?? "" }
                Text { width: 90; visible: list.width > 520; horizontalAlignment: Text.AlignRight; text: line.item?.dir ? "" : Hands.weight(line.item?.size ?? 0); color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
                Text { width: 116; horizontalAlignment: Text.AlignRight; text: Hands.when(line.item?.time ?? 0); color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
            }
            Grip { id: hand; anchors.fill: parent; row: line.index }
        }
        onCountChanged: currentIndex = Qt.binding(() => f.at)
        highlightFollowsCurrentItem: false
        currentIndex: f.at
        highlight: Rectangle {
            z: -1
            visible: f.active && !!list.currentItem
            y: (list.currentItem?.y ?? 0) + 1; width: list.width; height: 40; radius: 13
            color: Qt.alpha(Verre.accent, .10); border { width: 1; color: Qt.alpha(Verre.accent, .55) }
            Behavior on y { enabled: f.active && !f.still; SpringAnimation { spring: 6; damping: .42; mass: .6 } }
        }
    }
    Row {
        visible: f.mode === "list"
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 76; rightMargin: 30; topMargin: 12 }
        height: 24
        component Head: MouseArea {
            property string by
            property string name
            property bool atEnd: false
            height: 24; hoverEnabled: true
            onClicked: { if (f.sort === by) f.down = !f.down; else { f.sort = by; f.down = false } }
            Text { anchors { right: parent.atEnd ? parent.right : undefined; verticalCenter: parent.verticalCenter } text: parent.name + (f.sort === parent.by ? (f.down ? "  ↑" : "  ↓") : ""); color: f.sort === parent.by ? Verre.accent : parent.containsMouse ? Verre.ink : Verre.mute; font.family: Verre.face; font.pixelSize: 12 }
        }
        Head { width: parent.width - (list.width > 520 ? 206 : 116); by: "name"; name: "Name" }
        Head { width: 90; visible: list.width > 520; by: "size"; name: "Size"; atEnd: true }
        Head { width: 116; by: "time"; name: "Changed"; atEnd: true }
    }

    Bubbles { id: balls; anchors.fill: parent; folder: f; on: f.mode === "weight" && f.active }

    // The net, liquid like the rest.
    Rectangle {
        id: net
        property bool on: false
        property real x0: 0
        property real y0: 0
        property real x1: 0
        property real y1: 0
        readonly property real offset: f.view?.contentY ?? 0
        visible: on && Math.hypot(x1 - x0, y1 - y0) > 6
        x: Math.min(x0, x1); y: Math.min(y0, y1) - offset; width: Math.abs(x1 - x0); height: Math.abs(y1 - y0)
        radius: Math.min(18, width / 2, height / 2)
        color: Qt.alpha(Verre.accent, .12); border { width: 1; color: Qt.alpha(Verre.accent, .7) }
        function take() {
            const v = f.view, next = {}, l = Math.min(x0, x1) - v.x, r = Math.max(x0, x1) - v.x, t = Math.min(y0, y1), b = Math.max(y0, y1)
            const w = f.mode === "tiles" ? grid.cellWidth : list.width, h = f.mode === "tiles" ? grid.cellHeight : 42, per = f.across, off = f.mode === "tiles" ? 0 : 40
            for (let i = 0; i < f.rows.length; i++) {
                const cx = (i % per) * w, cy = Math.floor(i / per) * h + off
                if (cx + w - 14 > l && cx + 14 < r && cy + h - 12 > t && cy + 12 < b) next[f.rows[i].path] = true
            }
            f.picked = next
        }
    }

    Column {
        anchors.centerIn: parent
        visible: f.loaded && !f.rows.length && f.mode !== "weight"
        spacing: 10
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: f.problem ? "lock" : f.words ? "search_off" : f.path === "trash:" ? "delete" : "water_drop"; font.family: Verre.icons; font.pixelSize: 54; color: Qt.alpha(Verre.accent, .8) }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: f.problem || (f.words ? "Nothing here by that name" : f.path === "trash:" ? "The trash is empty" : "Nothing in here"); color: Qt.alpha(Verre.ink, .8); font.family: Verre.face; font.pixelSize: 18 }
    }
}
