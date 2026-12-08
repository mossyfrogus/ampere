import QtQuick
import "."

// Selected B: design/proposals/search-top-comparison-2026-11-17/index.html.
Item {
    id: overlay
    property Item inputOwner: null
    property Item dismissalArea: overlay
    property bool shown: false
    property bool pageActive: false
    readonly property bool editing: inputOwner ? inputOwner.fieldHasFocus : false
    property alias fieldHost: fieldSlot
    signal revealed()
    signal dismissRequested()
    function reveal() {
        leaveDelay.stop()
        if (!shown) { shown = true; revealed() }
    }
    function close() {
        leaveDelay.stop()
        if (inputOwner) inputOwner.releaseField()
        shown = false
    }
    function scheduleClose() {
        if (!editing && !activationHover.hovered && !panelHover.hovered) leaveDelay.restart()
    }
    onEditingChanged: { if (editing) reveal(); else scheduleClose() }
    Timer {
        id: leaveDelay; interval: 250
        onTriggered: if (!overlay.editing && !activationHover.hovered && !panelHover.hovered) overlay.shown = false
    }
    Item {
        objectName: "topSearchActivationZone"
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(540, parent.width - 80); height: 92
        HoverHandler {
            id: activationHover
            onHoveredChanged: { if (hovered) overlay.reveal(); else overlay.scheduleClose() }
        }
    }
    Item {
        id: panel
        objectName: "topSearchPanel"
        anchors.horizontalCenter: parent.horizontalCenter
        y: overlay.shown || overlay.pageActive ? 20 : 6
        width: Math.min(492, parent.width - 128)
        height: 44
        visible: opacity > 0
        enabled: overlay.shown || overlay.pageActive
        opacity: overlay.shown || overlay.pageActive ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
        Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        HoverHandler {
            id: panelHover
            onHoveredChanged: { if (hovered) leaveDelay.stop(); else overlay.scheduleClose() }
        }
        Item { id: fieldSlot; width: parent.width; height: 44 }
    }
    MouseArea {
        parent: overlay.dismissalArea
        anchors.fill: parent
        z: 9999
        enabled: overlay.shown && overlay.visible && !overlay.pageActive
        acceptedButtons: Qt.AllButtons
        onPressed: function(mouse) {
            if (overlay.inputOwner && overlay.inputOwner.containsInputPoint(parent, mouse.x, mouse.y)) mouse.accepted = false
        }
        onClicked: overlay.dismissRequested()
    }
}
