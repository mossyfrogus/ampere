import QtQuick
import QtQuick.Controls.Basic
import "."
Button {
    id: control
    property color restingColor: Theme.text
    padding: 0
    leftPadding: 0
    rightPadding: 0
    implicitHeight: 44
    font.family: Theme.font
    font.pixelSize: 15 * Theme.textScale
    background: Rectangle {
        color: "transparent"
        border.width: control.visualFocus ? 1 : 0
        border.color: Theme.primary
        radius: 3
    }
    contentItem: Text {
        text: control.text
        font: control.font
        color: !control.enabled ? "#777777" : control.hovered ? Theme.primary : control.restingColor
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignLeft
        elide: Text.ElideRight
    }
}
