import QtQuick
import Quickshell.Io
import Quickshell.Widgets

// Top drawer: wallpaper grid from ~/Pictures/Wallpapers, thumbnails cached once.
Item {
    id: w
    property bool active: false
    // Screen showing the picker: sizes the copies and receives the preview.
    required property var output
    anchors.fill: parent
    property var items: []
    // Thumbnails stay in GPU memory while delegates live; drop them once the drawer has slid away.
    property bool held: false
    Timer { id: release; interval: 1000; onTriggered: if (!w.active) w.held = false }
    onActiveChanged: if (active) {
        held = true
        field.text = ""
        field.input.forceActiveFocus()
        reader.running = true
    } else {
        release.restart()
        unpreview.restart()
    }

    Process {
        id: reader
        command: ["python3", Verre.control, "walls", Math.round(w.output.width * (w.output.devicePixelRatio || 1)) + "x" + Math.round(w.output.height * (w.output.devicePixelRatio || 1))]
        stdout: StdioCollector {
            onStreamFinished: {
                w.items = JSON.parse(text || "[]")
                // Settings from before thumbnails were stored: fill in the current one.
                const current = w.items.find(i => i.path === Verre.cfg.wallpaper)
                if (current && !Verre.cfg.wallpaperThumb) Verre.cfg.wallpaperThumb = current.thumb
                grid.currentIndex = Math.max(0, w.shown.findIndex(i => i.path === Verre.cfg.wallpaper))
                grid.positionViewAtIndex(grid.currentIndex, GridView.Center)
            }
        }
    }
    readonly property var shown: {
        const q = field.text.toLowerCase()
        return q ? items.filter(i => i.name.toLowerCase().includes(q)) : items
    }
    // The picture under the cursor shows as the wallpaper right away; Enter or a click keeps it,
    // closing the drawer without choosing goes back.
    function pick(item) {
        if (!item) return
        Verre.cfg.wallpaper = item.path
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
            if (w.active && item) Verre.preview(item.path === Verre.cfg.wallpaper ? null : item, w.output.name)
        }
    }
    // Cleared a moment after closing, once the backdrop has read a just-saved choice.
    Timer { id: unpreview; interval: 300; onTriggered: if (!w.active) Verre.preview(null) }

    Field {
        id: field
        anchors { left: parent.left; top: parent.top; margins: 18 }
        width: 340
        hint: "Fonds d’écran"
        icon: "wallpaper"
        input.onTextChanged: grid.currentIndex = 0
        input.Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) Verre.stage = ""
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) grid.moveCurrentIndexRight()
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) grid.moveCurrentIndexLeft()
            else if (event.key === Qt.Key_Down) grid.moveCurrentIndexDown()
            else if (event.key === Qt.Key_Up) grid.moveCurrentIndexUp()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) w.pick(w.shown[grid.currentIndex])
            else return
            event.accepted = true
        }
    }
    MouseArea {
        anchors { right: parent.right; verticalCenter: field.verticalCenter; rightMargin: 18 }
        width: dice.implicitWidth + 40; height: 46
        hoverEnabled: true
        onClicked: if (w.items.length) w.pick(w.items[Math.floor(Math.random() * w.items.length)])
        Rectangle { anchors.fill: parent; radius: 23; color: parent.containsMouse ? Qt.alpha(Verre.accent, .18) : Verre.raised }
        Text { id: dice; anchors.centerIn: parent; text: "Au hasard"; color: Verre.accent; font.family: Verre.face; font.pixelSize: 15 }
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
            onEntered: grid.currentIndex = index
            onClicked: w.pick(modelData)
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
                    }
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: grid.count === 0
            text: reader.running ? "Préparation des miniatures…" : "Aucun fond trouvé"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }
}
