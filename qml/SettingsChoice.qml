import QtQuick
import QtQuick.Controls.Basic
import "."
ComboBox {
    id: control
    implicitWidth: 180
    implicitHeight: 44
    font.family: Theme.font
    font.pixelSize: 14 * Theme.textScale
    leftPadding: 0
    rightPadding: 24
    background: Rectangle { color: "transparent"; border.width: control.activeFocus ? 1 : 0; border.color: Theme.primary; radius: 3 }
    contentItem: Text { text: control.displayText; font: control.font; color: !control.enabled ? Theme.textDim : control.hovered ? Theme.primary : Theme.text; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight }
    indicator: Canvas {
        width: 12; height: 8; x: control.width - width; y: (control.height - height) / 2
        onPaint: { var c=getContext("2d"); c.clearRect(0,0,width,height); c.strokeStyle=Theme.textDim; c.lineWidth=1.4; c.beginPath(); c.moveTo(1,1); c.lineTo(6,6); c.lineTo(11,1); c.stroke() }
    }
    delegate: ItemDelegate {
        width: control.width
        text: modelData
        font: control.font
        contentItem: Text { text: modelData; font: control.font; color: highlighted ? Theme.primary : Theme.text; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
        background: Rectangle { radius: 5; color: highlighted ? Qt.alpha(Theme.primary, .12) : "transparent" }
        highlighted: control.highlightedIndex === index
    }
    popup: Popup {
        y: control.height + 4
        width: Math.max(160, control.width)
        padding: 6
        implicitHeight: Math.min(contentItem.implicitHeight + 12, 280)
        background: Rectangle { color: Theme.surface; radius: 8; border.width: 1; border.color: Theme.washHair }
        contentItem: ListView { clip: true; implicitHeight: contentHeight; model: control.popup.visible ? control.delegateModel : null; currentIndex: control.highlightedIndex; ScrollIndicator.vertical: ScrollIndicator {} }
    }
}
