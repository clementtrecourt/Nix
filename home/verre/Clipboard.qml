import QtQuick
import Quickshell.Io

// Left drawer: cliphist history, text and images. Enter copies, Suppr forgets.
Item {
    id: c
    property bool active: false
    anchors.fill: parent
    property var items: []
    // Field, then the entries, up to most of the screen.
    readonly property real wanted: 18 + 46 + 12 + (list.count ? list.contentHeight : 64) + 20
    // Thumbnails stay in GPU memory while delegates live; drop them once the drawer has slid away.
    property bool held: false
    Timer { id: release; interval: 1000; onTriggered: if (!c.active) c.held = false }
    onActiveChanged: if (active) { held = true; field.text = ""; list.currentIndex = 0; field.input.forceActiveFocus(); reader.running = true } else release.restart()

    Process {
        id: reader
        command: ["python3", Verre.control, "clips"]
        stdout: StdioCollector { onStreamFinished: c.items = JSON.parse(text || "[]") }
    }
    readonly property var shown: {
        const q = field.text.toLowerCase()
        return q ? items.filter(i => i.text.toLowerCase().includes(q)) : items
    }
    function copy(item) {
        if (!item) return
        Verre.act(["copy", item.id])
        Verre.stage = ""
        Verre.say("Copied")
    }
    function forget(item) {
        if (!item) return
        Verre.act(["forget", item.id])
        items = items.filter(i => i.id !== item.id)
    }

    Field {
        id: field
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        hint: "Clipboard"
        icon: "content_paste"
        input.onTextChanged: list.currentIndex = 0
        input.Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) Verre.stage = ""
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) list.incrementCurrentIndex()
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) list.decrementCurrentIndex()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) c.copy(c.shown[list.currentIndex])
            else if (event.key === Qt.Key_Delete) c.forget(c.shown[list.currentIndex])
            else return
            event.accepted = true
        }
    }
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; margins: 18; topMargin: 12 }
        model: c.held ? c.shown : []
        spacing: 4
        clip: true
        highlightMoveDuration: Verre.ms(200)
        highlight: Rectangle { radius: 16; color: Qt.alpha(Verre.accent, .14); border.color: Qt.alpha(Verre.accent, .35) }
        delegate: MouseArea {
            id: row
            required property var modelData
            required property int index
            readonly property bool picture: modelData.image !== ""
            readonly property string body: modelData.text.trim()
            readonly property bool colour: /^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(body)
            readonly property bool link: /^https?:\/\/\S+$/.test(body)
            readonly property bool code: !link && (/[{};]\s*(\n|$)|^\s*(for|if|def|const|import|sudo|git|cd|ssh)\b|=>|\$\(/.test(body) || /^(\/|~\/)\S+$/.test(body))
            width: list.width
            height: picture ? 118 : Math.min(76, label.implicitHeight + 24)
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onPositionChanged: list.currentIndex = index
            onClicked: event => event.button === Qt.MiddleButton ? c.forget(modelData) : c.copy(modelData)
            Image {
                visible: row.picture
                anchors { fill: parent; margins: 8 }
                source: row.picture ? "file://" + row.modelData.image : ""
                sourceSize.height: 200
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: Image.AlignLeft
                asynchronous: true; cache: false
            }
            Rectangle {
                visible: !row.picture
                x: 12; anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30; radius: 15
                color: row.colour ? row.body : Qt.alpha(Verre.accent, .10)
                Text { anchors.centerIn: parent; visible: !row.colour; text: row.link ? "link" : row.code ? "code" : "notes"; font.family: Verre.icons; font.pixelSize: 18; color: Verre.accent }
            }
            Text {
                id: label
                visible: !row.picture
                anchors { left: parent.left; leftMargin: 54; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
                text: row.link ? row.body.replace(/^https?:\/\/(www\.)?/, "") : row.modelData.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: Verre.ink
                font.family: row.code ? "JetBrainsMono Nerd Font" : Verre.face
                font.pixelSize: row.code ? 13 : 14
            }
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: reader.running ? "Reading…" : "Nothing copied yet"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }
}
