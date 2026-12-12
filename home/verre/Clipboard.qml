import QtQuick
import Quickshell.Io

// Left drawer: cliphist history, text and images. Enter copies, Suppr forgets.
Item {
    id: c
    property bool active: false
    anchors.fill: parent
    property var items: []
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
        Verre.say("Copié")
    }
    function forget(item) {
        if (!item) return
        Verre.act(["forget", item.id])
        items = items.filter(i => i.id !== item.id)
    }

    Field {
        id: field
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        hint: "Presse-papiers"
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
            width: list.width
            height: picture ? 118 : Math.min(76, label.implicitHeight + 24)
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onEntered: list.currentIndex = index
            onClicked: event => event.button === Qt.MiddleButton ? c.forget(modelData) : c.copy(modelData)
            Image {
                visible: row.picture
                anchors { fill: parent; margins: 8 }
                source: row.picture ? "file://" + row.modelData.image : ""
                sourceSize.height: 200
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: Image.AlignLeft
                asynchronous: true
            }
            Text {
                id: label
                visible: !row.picture
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
                text: row.modelData.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: Verre.ink
                font.family: Verre.face
                font.pixelSize: 14
            }
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: reader.running ? "Lecture…" : "Historique vide"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }
}
