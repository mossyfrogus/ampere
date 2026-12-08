import QtQuick
import "."

Item {
    id: control
    implicitWidth: 44
    implicitHeight: 44
    property var shuffleContext: ({ kind: "queue", label: "CURRENT QUEUE" })
    property int glyphSize: 16
    readonly property string mode: backend.contextShuffleMode || "off"
    readonly property bool active: mode === "standard" || mode === "smart"
    readonly property string nextMode: backend.contextShuffleNextMode || (mode === "standard" ? "Smart" : "Standard")

    // A second visual cue survives palettes where the accent is subtle.
    Rectangle {
        objectName: "shuffleActiveDot"
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 + control.glyphSize / 2 + 4
        width: 4
        height: 4
        radius: 2
        color: Theme.primary
        visible: control.active
    }

    GlowButton {
        id: trigger
        objectName: "contextShuffleControl"
        anchors.fill: parent
        implicitWidth: 44
        implicitHeight: 44
        icon: control.mode === "smart" ? "smart-shuffle" : "shuffle"
        active: control.active
        iconOnly: true
        glyphSize: control.glyphSize
        tip: (control.mode === "off" ? "Shuffle off" :
              control.mode === "standard" ? "Standard shuffle active" :
              "Smart shuffle active") + " · next: " + control.nextMode
        tooltipEnabled: false
        Accessible.name: tip
        onClicked: backend.cycleContextShuffle(control.shuffleContext)
    }
}
