import QtQuick
import QtQuick.Controls.Basic
import "."
Button {
    id: control
    property string settingTitle: ""
    implicitWidth:32; implicitHeight:32
    padding:4
    Accessible.name: "Reset " + settingTitle + " to default"
    ToolTip.visible: hovered
    ToolTip.delay:500
    ToolTip.text: Accessible.name
    background: Rectangle { color:"transparent";radius:3;border.width:control.visualFocus?1:0;border.color:Theme.primary }
    contentItem: BrandMark { opacity:!control.enabled?0.22:control.hovered?1:0.55 }
}
