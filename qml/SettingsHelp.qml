import QtQuick
import QtQuick.Controls.Basic
import "."
Button {
    id: control
    property string explanation: ""
    property var owner: null
    readonly property bool pinned: owner && owner.pinnedHelp === control
    function dismiss() { delay.stop(); tip.close() }
    implicitWidth: 32; implicitHeight: 32
    padding: 0
    Accessible.name: explanation
    background: Rectangle { color: "transparent"; border.width: control.activeFocus ? 1 : 0; border.color: Theme.primary; radius: 3 }
    contentItem: Item {
        Rectangle { width: 12; height: 12; radius: 6; anchors.centerIn: parent; color: "transparent"; border.color: control.hovered ? Theme.primary : "#969592"
            Text { anchors.centerIn: parent; text: "i"; color: parent.border.color; font.family: Theme.font; font.pixelSize: 9 }
        }
    }
    onHoveredChanged: { if (hovered) delay.restart(); else { delay.stop(); if (!pinned) tip.close() } }
    onClicked: {
        delay.stop()
        if (pinned) { owner.pinnedHelp = null; tip.close() }
        else { if (owner && owner.pinnedHelp) owner.pinnedHelp.dismiss(); if (owner) owner.pinnedHelp = control; tip.open() }
    }
    onActiveFocusChanged: { if (activeFocus) tip.open(); else if (!pinned && !hovered) tip.close() }
    onVisibleChanged: if (!visible) dismiss()
    Timer { id: delay; interval: 500; onTriggered: if (control.hovered) tip.open() }
    Popup {
        id: tip
        y: control.height + 4
        x: Math.min(0, control.Window.window ? control.Window.window.width - control.mapToItem(null,0,0).x - width - 16 : 0)
        width: 280; padding: 14
        closePolicy: Popup.CloseOnEscape
        onClosed: if (control.pinned) control.owner.pinnedHelp = null
        background: Rectangle { color: Theme.surface; radius: 8; border.color: Theme.washHair; border.width: 1 }
        contentItem: Text { text: control.explanation; wrapMode: Text.WordWrap; font.family: Theme.font; font.pixelSize: 13; color: Theme.text; lineHeight: 1.35 }
    }
}
