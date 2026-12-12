import QtQuick

// Search pill shared by the launcher, clipboard and wallpaper drawers.
Rectangle {
    id: f
    property alias input: t
    property alias text: t.text
    property string hint
    property string icon: "search"
    height: 46
    radius: height / 2
    color: Verre.raised
    border.width: 1
    border.color: Qt.alpha(Verre.accent, t.activeFocus ? .55 : .18)
    Behavior on border.color { ColorAnimation { duration: Verre.ms(180) } }
    Text {
        id: glyph
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        text: f.icon
        font.family: Verre.icons
        font.pixelSize: 22
        color: Verre.accent
    }
    Text {
        anchors.fill: t
        verticalAlignment: Text.AlignVCenter
        visible: !t.text
        text: f.hint
        color: Verre.mute
        font: t.font
    }
    TextInput {
        id: t
        anchors.fill: parent
        anchors.leftMargin: 48
        anchors.rightMargin: 18
        verticalAlignment: TextInput.AlignVCenter
        color: Verre.ink
        selectionColor: Qt.alpha(Verre.accent, .4)
        font.family: Verre.face
        font.pixelSize: 17
        clip: true
    }
}
