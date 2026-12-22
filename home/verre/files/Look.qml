import QtQuick

// What the chosen file is, without opening it: picture, page, text in colours, names in an archive.
Item {
    id: l
    property var item: null
    property int more: 0                 // others chosen with it
    property real weight: 0
    property bool active: false
    property var facts: null
    signal order(string name)
    readonly property string path: active && item ? item.path + "|" + item.time : ""
    onPathChanged: later.restart()
    // Arrow keys run through files faster than they are worth reading.
    Timer { id: later; interval: 90; onTriggered: { const want = l.path; if (!want) return; Hands.ask({ do: "preview", path: l.item.path }, r => { if (l.path === want) { l.facts = r; page.contentY = 0 } }) } }
    readonly property bool fits: facts && item && facts.path === item.path
    Column {
        id: col
        x: 26; y: 26; width: parent.width - 48
        spacing: 12
        Item {
            id: stage
            readonly property bool wordy: l.fits && !!l.facts.html
            width: parent.width; height: wordy ? Math.min(l.height - 268, Math.max(150, words.implicitHeight + 28)) : Math.min(l.height - 290, 340)
            Image {
                id: big
                visible: false
                source: l.fits && l.facts.picture ? Hands.url(l.facts.picture) : ""
                asynchronous: true; mipmap: true; cache: false
            }
            ShaderEffect {
                visible: big.status === Image.Ready
                readonly property real ratio: big.implicitWidth / Math.max(1, big.implicitHeight)
                readonly property real wide: Math.min(parent.width, parent.height * ratio)
                anchors.centerIn: parent
                width: wide; height: wide / Math.max(.05, ratio)
                property var source: big
                property color accent: Verre.accent
                property size full: Qt.size(width, height)
                property vector2d sun: Verre.sun
                property real radius: 18
                property real has: 1
                property real hot: .55
                property real tint: .1
                fragmentShader: Qt.resolvedUrl("shaders/tile.frag.qsb")
                opacity: visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Verre.ms(180) } }
            }
            Tile { anchors.centerIn: parent; width: 230; height: 180; visible: big.status !== Image.Ready && !stage.wordy && !(l.fits && l.facts.names?.length); item: l.item; chosen: true }
            Rectangle {
                anchors.fill: parent; radius: 18; color: Verre.raised
                visible: stage.wordy || (l.fits && !!l.facts.names?.length)
                Flickable {
                    id: page
                    anchors { fill: parent; margins: 14 }
                    clip: true; contentWidth: words.implicitWidth; contentHeight: words.implicitHeight; boundsBehavior: Flickable.StopAtBounds
                    Text {
                        id: words
                        // Escaped by hands.py: nothing in the file can draw or fetch.
                        textFormat: stage.wordy ? Text.RichText : Text.PlainText
                        text: !l.fits ? "" : l.facts.html ?? (l.facts.names ?? []).join("\n")
                        color: Qt.alpha(Verre.ink, .86); font.family: "monospace"; font.pixelSize: 12; lineHeight: 1.2
                    }
                }
            }
        }
        Text { width: parent.width; text: l.more ? l.more + 1 + " chosen" : l.item?.name ?? ""; textFormat: Text.PlainText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideMiddle; color: Verre.ink; font.family: Verre.face; font.pixelSize: 19; font.weight: Font.Medium }
        Text {
            width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.35
            text: {
                if (!l.item) return ""
                if (l.more) return l.weight ? Hands.weight(l.weight) + " together, folders apart" : "Folders"
                const f = l.fits ? l.facts : {}, a = []
                a.push(l.item.dir ? (f.count === undefined || f.count < 0 ? "Folder" : f.count + (f.count === 1 ? " item" : " items")) : Hands.weight(l.item.size) + (f.width ? "  ·  " + f.width + " × " + f.height : ""))
                a.push("Changed " + Qt.locale("en_GB").toString(new Date(l.item.time * 1000), "d MMMM yyyy, HH:mm"))
                if (l.item.was) a.push("Was in " + Hands.parent(l.item.was).replace(Hands.home, "~"))
                return a.join("\n")
            }
            textFormat: Text.PlainText; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13
        }
        Row {
            spacing: 8
            Pill { visible: !l.item?.was; size: 42; icon: "open_in_new"; text: "Open"; on: true; onClicked: l.order("open") }
            Pill { visible: !!l.item?.was; size: 42; icon: "undo"; text: "Put back"; on: true; onClicked: l.order("restore") }
            Pill { visible: !l.item?.was; size: 42; icon: "content_copy"; onClicked: l.order("copy") }
            Pill { visible: !l.item?.was; size: 42; icon: "edit"; onClicked: l.order("rename") }
            Pill { visible: !l.item?.was; size: 42; icon: "delete"; onClicked: l.order("trash") }
        }
    }
}
