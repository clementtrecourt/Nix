import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications

// One notification. Left click runs its default action, right click dismisses it.
// As a popup it leaves the screen after a while (kept in the history); hovering holds it.
MouseArea {
    id: card
    required property var n
    property bool popup: false
    width: parent ? parent.width : 360
    height: content.implicitHeight + 28
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    readonly property bool critical: n.urgency === NotificationUrgency.Critical
    readonly property string picture: n.image || (n.appIcon.startsWith("/") || n.appIcon.startsWith("file:")
        ? n.appIcon : Quickshell.iconPath(n.appIcon || n.desktopEntry || "dialog-information", "dialog-information"))

    onClicked: event => {
        if (event.button === Qt.RightButton) { n.dismiss(); return }
        const main = n.actions.find(a => a.identifier === "default")
        if (main) { main.invoke(); Verre.stage = "" }
        else if (popup) Verre.drop(n)
    }
    Connections { target: card.n; function onClosed() { Verre.drop(card.n) } }
    Timer {
        // Critical ones stay until handled, like other desktops do.
        running: card.popup && !card.critical && !card.containsMouse
        interval: card.n.expireTimeout > 0 ? card.n.expireTimeout : 5500
        onTriggered: Verre.drop(card.n)
    }

    Rectangle {
        anchors.fill: parent
        radius: 22
        color: card.containsMouse ? Qt.alpha(Verre.accent, .10) : Verre.raised
        border.width: card.critical ? 1.5 : 0
        border.color: "#ff8a80"
        Behavior on color { ColorAnimation { duration: Verre.ms(160) } }
    }
    Row {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 12
        ClippingRectangle {
            width: 40; height: 40; radius: 12
            color: "transparent"
            Image {
                anchors.fill: parent
                source: card.picture
                sourceSize: Qt.size(80, 80)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
        Column {
            width: parent.width - 52
            spacing: 3
            Item {
                width: parent.width; height: title.implicitHeight
                Text {
                    id: title
                    width: parent.width - when.implicitWidth - 8
                    text: card.n.summary || card.n.appName
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    color: Verre.ink; font.family: Verre.face; font.pixelSize: 15; font.weight: Font.Medium
                }
                Text {
                    id: when
                    anchors.right: parent.right
                    text: Verre.since(card.n)
                    color: Verre.mute; font.family: Verre.face; font.pixelSize: 12
                }
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: card.n.body
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: card.popup ? 3 : 6
                elide: Text.ElideRight
                color: Qt.alpha(Verre.ink, .78); font.family: Verre.face; font.pixelSize: 13
                linkColor: Verre.accent
                onLinkActivated: link => Qt.openUrlExternally(link)
            }
            Flow {
                width: parent.width
                spacing: 6
                topPadding: 4
                visible: actionRepeater.count > 0
                Repeater {
                    id: actionRepeater
                    model: card.n.actions.filter(a => a.identifier !== "default" && a.text)
                    delegate: MouseArea {
                        required property var modelData
                        width: label.implicitWidth + 24; height: 30
                        hoverEnabled: true
                        onClicked: { modelData.invoke(); Verre.drop(card.n) }
                        Rectangle { anchors.fill: parent; radius: 15; color: parent.containsMouse ? Qt.alpha(Verre.accent, .22) : Qt.alpha(Verre.accent, .10) }
                        Text { id: label; anchors.centerIn: parent; text: parent.modelData.text; color: Verre.accent; font.family: Verre.face; font.pixelSize: 13 }
                    }
                }
            }
        }
    }
}
