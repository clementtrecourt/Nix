import QtQuick

// What a file looks like: its picture, a folder with its first pictures sticking out, or a glyph.
Item {
    id: t
    property var item: null
    property bool hot: false
    property bool chosen: false
    property real glyphSize: Math.min(width, height) * .30
    property var info: null
    property int side: 512
    function look() { info = item ? Object.assign({}, Hands.peek(item)) : null }
    onItemChanged: look()
    Component.onCompleted: look()
    Connections { target: Hands; function onPeeked(path) { if (path === t.item?.path) t.look() } }
    property real heat: hot || chosen ? 1 : 0
    Behavior on heat { NumberAnimation { duration: Verre.ms(180) } }

    // ---- a file
    Image {
        id: pic
        visible: false
        source: t.info?.thumb ? Hands.url(t.info.thumb) : ""
        asynchronous: true; mipmap: true; cache: false
    }
    readonly property bool shows: pic.status === Image.Ready && !item?.dir
    readonly property real ratio: shows ? pic.implicitWidth / Math.max(1, pic.implicitHeight) : 0
    ShaderEffect {
        id: sheet
        visible: !t.item?.dir
        // A print keeps its proportions; the glass of the others is a sheet.
        readonly property real most: Math.min(t.width, t.height * Math.max(.5, Math.min(2.2, t.ratio)))
        anchors.centerIn: parent
        width: t.shows ? most : t.height * .74
        height: t.shows ? most / Math.max(.5, Math.min(2.2, t.ratio)) : t.height * .92
        property var source: pic
        property color accent: Verre.accent
        property size full: Qt.size(width, height)
        property vector2d sun: Verre.sun
        property real radius: Math.min(14, height * .16)
        property real has: t.shows ? 1 : 0
        Behavior on has { NumberAnimation { duration: 180 } }
        property real hot: t.heat
        property real tint: .17 + .10 * t.heat
        fragmentShader: Qt.resolvedUrl("shaders/tile.frag.qsb")
    }
    Column {
        anchors.centerIn: parent
        visible: !t.item?.dir && !t.shows
        spacing: 2
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: t.item ? Hands.glyph(t.item) : ""; font.family: Verre.icons; font.pixelSize: t.glyphSize; color: Verre.accent }
        Text {
            readonly property string ext: t.item && /\.[^.]{1,5}$/.test(t.item.name) ? t.item.name.split(".").pop().toLowerCase() : ""
            anchors.horizontalCenter: parent.horizontalCenter
            visible: ext !== "" && t.height > 70
            text: ext; font.family: Verre.face; font.pixelSize: Math.max(10, t.height * .105); color: Qt.alpha(Verre.ink, .62)
        }
    }

    // ---- a folder: a pocket of glass
    Item {
        visible: !!t.item?.dir
        anchors.centerIn: parent
        width: Math.min(t.width, t.height * 1.28); height: t.height * .94
        Rectangle { x: 0; y: parent.height * .06; width: parent.width * .46; height: parent.height * .4; radius: parent.height * .12; color: Qt.tint("#000000", Qt.alpha(Verre.accent, .34 + .1 * t.heat)) }
        Rectangle { y: parent.height * .15; width: parent.width; height: parent.height * .80; radius: parent.height * .13; color: Qt.tint("#000000", Qt.alpha(Verre.accent, .26 + .1 * t.heat)) }
        Repeater {
            model: t.info?.inside ?? []
            delegate: ShaderEffect {
                required property int index
                required property string modelData
                readonly property int n: t.info.inside.length
                width: parent.width * (n > 1 ? .52 : .74); height: parent.height * .58
                x: n > 1 ? parent.width * (.07 + .86 * index / (n - 1)) - width * index / (n - 1) : (parent.width - width) / 2
                // They come up a little when one is about to look inside.
                y: parent.height * (.11 - .10 * t.heat - (index === 1 ? .05 : 0))
                rotation: n > 1 ? (index - (n - 1) / 2) * (5 + 3 * t.heat) : 0
                Behavior on y { NumberAnimation { duration: Verre.ms(360); easing.type: Easing.OutBack } }
                property var source: Image { source: Hands.url(modelData); visible: false; asynchronous: true; mipmap: true; cache: false; sourceSize.width: 256 }
                property color accent: Verre.accent
                property size full: Qt.size(width, height)
                property vector2d sun: Verre.sun
                property real radius: 8
                property real has: source.status === Image.Ready ? 1 : 0
                property real hot: t.heat * .5
                property real tint: .2
                fragmentShader: Qt.resolvedUrl("shaders/tile.frag.qsb")
            }
        }
        ShaderEffect {
            y: parent.height * (t.info?.inside?.length ? .44 : .30); width: parent.width; height: parent.height - y
            property var source: pic
            property color accent: Verre.accent
            property size full: Qt.size(width, height)
            property vector2d sun: Verre.sun
            property real radius: parent.height * .13
            property real has: 0
            property real hot: t.heat
            property real tint: .36 + .12 * t.heat
            fragmentShader: Qt.resolvedUrl("shaders/tile.frag.qsb")
            Text { anchors.centerIn: parent; text: t.item ? (t.info, Hands.glyph(t.item)) : ""; font.family: Verre.icons; font.pixelSize: Math.min(parent.height * .62, t.glyphSize); color: Verre.accent }
        }
    }
    Text {
        visible: !!t.item?.link
        anchors { right: parent.right; bottom: parent.bottom }
        text: "link"; font.family: Verre.icons; font.pixelSize: 15; color: Verre.mute
    }
}
