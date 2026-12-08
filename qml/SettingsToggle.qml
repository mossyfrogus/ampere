import QtQuick
import QtQuick.Controls.Basic
import "."
Button {
    id: control
    property bool on: false
    signal toggledByUser(bool value)
    implicitWidth: 88
    implicitHeight: 44
    padding: 0
    onClicked: toggledByUser(!on)
    Accessible.name: text
    Accessible.role: Accessible.CheckBox
    Accessible.checked: on
    background: Rectangle { color: "transparent"; border.width: control.activeFocus ? 1 : 0; border.color: Theme.primary; radius: 3 }
    contentItem: Item {
        Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: control.on ? "On" : "Off"; color: control.hovered ? Theme.primary : Theme.textDim; font.family: Theme.font; font.pixelSize: 13 * Theme.textScale }
        Rectangle {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            width: 42; height: 24; radius: 12
            color: control.on ? Theme.primary : "#363638"
            border.width: control.on ? 0 : 1
            border.color: "#88888c"
            Rectangle { width: 20; height: 20; radius: 10; y: 2; x: control.on ? 20 : 2; color: control.on ? ((Theme.primary.r * .299 + Theme.primary.g * .587 + Theme.primary.b * .114) > .55 ? "#202124" : "#ffffff") : "#b6b6ba"; Behavior on x { enabled: Theme.pageAnim; NumberAnimation { duration: 160 } } }
        }
    }
}
