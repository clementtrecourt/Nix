import QtQuick
import Quickshell
import Quickshell.Wayland

// One window per edge, holding the frame's exclusive zone. Its own file: an inline
// component fails on hot reload ("Margin is not a type").
PanelWindow {
    required property string side
    required property int edge
    WlrLayershell.namespace: "verre-margin-" + side
    color: "transparent"
    mask: Region {}
    anchors {
        top: side !== "bottom"
        bottom: side !== "top"
        left: side !== "right"
        right: side !== "left"
    }
    implicitWidth: Math.max(1, edge)
    implicitHeight: Math.max(1, edge)
    exclusiveZone: edge
}
