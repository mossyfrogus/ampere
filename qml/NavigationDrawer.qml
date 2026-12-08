import QtQuick
import QtQuick.Controls.Basic
import "."

// Approved Soft Edge: design/proposals/navigation-hover-2026-11-17/index.html.
FocusScope {
    id: drawer
    property string currentMode: "now"
    property string currentSection: "albums"
    property bool menuOpen: false
    property bool pinned: false
    property bool searchMode: false
    property bool showSearchSlot: true
    property int focusedLinks: 0
    property bool searchFocused: false
    property Item dismissalArea: drawer
    property Item searchInput: null
    signal dismissRequested()
    function isMenuControl(x, y) {
        if (searchInput && searchInput.containsInputPoint(drawer, x, y)) return true
        if (!searchMode) {
            for (var i = 0; i < navLinks.count; ++i) {
                var link = navLinks.itemAt(i)
                var p = link.mapFromItem(drawer, x, y)
                if (p.x >= 0 && p.x < link.width && p.y >= 0 && p.y < link.height) return true
            }
        }
        return false
    }
    // The first click away dismisses the overlay, without activating the page beneath it.
    MouseArea {
        parent: drawer.dismissalArea
        anchors.fill: parent
        z: 10000
        enabled: drawer.menuOpen && drawer.visible
        acceptedButtons: Qt.AllButtons
        onPressed: function(mouse) {
            var p = drawer.mapFromItem(parent, mouse.x, mouse.y)
            if (drawer.isMenuControl(p.x, p.y)) mouse.accepted = false
        }
        onClicked: drawer.dismissRequested()
    }
    property alias searchHost: searchSlot
    property real contentInset: -1
    readonly property real activationWidth: contentInset >= 0 ? Math.max(12, contentInset - 12) : Math.max(12, (width < 800 ? 28 : Math.max(48, width * 0.05)) - 12)
    readonly property real retentionWidth: Math.min(width, Math.max(activationWidth + 12, 220, Math.min(245, width * 0.0957)))
    readonly property real panelWidth: Math.min(width, width < 800 ? 430 : 460)
    readonly property bool compactHeight: height < 650
    // Observe the stable ancestor, not sibling hitboxes or animated content.
    // Descendant link controls can receive events without stealing retention.
    // Track the whole menu only while open. An enabled full-window observer
    // steals sibling page hover delivery even when the menu is invisible.
    HoverHandler { id: pointerTracker; enabled: drawer.menuOpen }
    readonly property bool pointerInActivation: pointerTracker.hovered
        && pointerTracker.point.position.x >= 0
        && pointerTracker.point.position.x < activationWidth
    readonly property bool pointerInRetention: pointerTracker.hovered
        && pointerTracker.point.position.x >= 0
        && pointerTracker.point.position.x < (searchMode ? panel.width : retentionWidth)
    onPointerInActivationChanged: { if (pointerInActivation) openMenu() }
    onPointerInRetentionChanged: {
        if (pointerInRetention) closeDelay.stop()
        else { drawer.focus = false; scheduleClose() }
    }
    function moveSelection(step) {
        if (!navLinks.count) return
        var index = -1
        for (var i = 0; i < navLinks.count; ++i)
            if (navLinks.itemAt(i).activeFocus) { index = i; break }
        if (index < 0) index = step < 0 ? navLinks.count - 1 : 0
        else index = (index + step + navLinks.count) % navLinks.count
        navLinks.itemAt(index).forceActiveFocus(Qt.TabFocusReason)
    }
    function activateSelection() {
        if (!focusedLinks) moveSelection(0)
        for (var i = 0; i < navLinks.count; ++i)
            if (navLinks.itemAt(i).activeFocus) { navLinks.itemAt(i).activate(); return }
    }
    Shortcut { sequence: "Down"; enabled: drawer.visible && drawer.menuOpen && !drawer.searchFocused; onActivated: drawer.moveSelection(1) }
    Shortcut { sequence: "Up"; enabled: drawer.visible && drawer.menuOpen && !drawer.searchFocused; onActivated: drawer.moveSelection(-1) }
    Shortcut { sequences: ["Return", "Enter"]; enabled: drawer.visible && drawer.menuOpen && !drawer.searchFocused; onActivated: drawer.activateSelection() }
    signal navigate(string destination)
    function openMenu() { closeDelay.stop(); menuOpen = true }
    function closeMenu() { closeDelay.stop(); pinned = false; menuOpen = false; drawer.focus = false }
    function scheduleClose() {
        if (!pinned && !searchFocused && focusedLinks === 0 && !pointerInRetention)
            closeDelay.restart()
    }
    onSearchFocusedChanged: { if (searchFocused) openMenu(); else scheduleClose() }
    Timer {
        id: closeDelay; interval: 0
        onTriggered: if (!drawer.pinned && !drawer.searchFocused && drawer.focusedLinks === 0 && !drawer.pointerInRetention) drawer.menuOpen = false
    }
    ShaderEffect {
        id: menuShade
        width: Math.min(drawer.width * 0.82, 660); height: parent.height
        opacity: drawer.menuOpen ? 1 : 0
        property real tint: 0.85
        fragmentShader: "shaders/navigationfade.frag.qsb"
        Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.InOutQuad } }
    }
    MouseArea {
        id: edge; objectName: "navigationActivationZone"
        HoverHandler {
            onHoveredChanged: if (hovered) drawer.openMenu()
        }
        width: drawer.activationWidth; height: parent.height
        onClicked: { drawer.pinned = !drawer.pinned; drawer.openMenu(); drawer.scheduleClose() }
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: "Open navigation"
        Accessible.onPressAction: { drawer.pinned = true; drawer.openMenu() }
        Keys.onReturnPressed: { drawer.pinned = !drawer.pinned; drawer.openMenu() }
    }
    Item {
        id: panel
        width: drawer.searchMode && drawer.width >= 1000 ? 380 : drawer.panelWidth
        height: drawer.searchMode && drawer.width < 1000 ? (drawer.compactHeight ? 280 : 314) : parent.height
        visible: opacity > 0; enabled: drawer.menuOpen
        opacity: drawer.menuOpen ? 1 : 0
        x: drawer.menuOpen ? 0 : -10
        Behavior on opacity { NumberAnimation { duration: 250 } }
        Behavior on x { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        // No pointer-blocking plane over the edge gutter.
        Flickable {
            id: scroller; objectName: "navigationScroller"
            x: 36; width: parent.width - 36; height: parent.height
            contentHeight: contents.height + 40
            // Search history extends below the compact field panel; navigation
            // remains clipped while its destination list is present.
            clip: !drawer.searchMode
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: contents
                x: drawer.width < 800 ? 4 : 20
                width: parent.width - x - 36
                spacing: 0
                Item { width: 1; height: drawer.compactHeight ? 20 : 42 }
                Row { spacing: 8; BrandMark { width: 24; height: 24; opacity: 0.75 } Text { anchors.verticalCenter: parent.verticalCenter; text: "AMPERE"; color: "#aaaaaa"; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 2.8 } }
                Item { width: 1; height: drawer.compactHeight ? 15 : 26 }
                Item { id: searchSlot; width: Math.min(parent.width, 280); height: drawer.showSearchSlot ? 44 : 0; visible: drawer.showSearchSlot }
                Item { width: 1; height: drawer.showSearchSlot ? (drawer.compactHeight ? 15 : 30) : 0 }
                Repeater {
                    id: navLinks
                    model: drawer.searchMode ? [] : ["Now Playing", "Albums", "Artists", "Folders", "Genres", "Playlists", "Songs", "Settings"]
                    delegate: Item {
                        id: link
                        required property string modelData
                        required property int index
                        readonly property string destination: modelData === "Now Playing" ? "now" : modelData.toLowerCase()
                        readonly property bool selected: destination === "now" ? drawer.currentMode === "now" : destination === "settings" ? drawer.currentMode === "settings" : drawer.currentMode === "browse" && drawer.currentSection === destination
                        width: Math.min(contents.width, linkText.implicitWidth + 16)
                        height: (drawer.compactHeight ? 41 : 55) + (index === 0 || index === 6 ? (drawer.compactHeight ? 12 : 24) : 0)
                        activeFocusOnTab: drawer.menuOpen
                        onActiveFocusChanged: {
                            drawer.focusedLinks += activeFocus ? 1 : -1
                            if (activeFocus) {
                                closeDelay.stop()
                                var point = link.mapToItem(contents, 0, 0)
                                scroller.contentY = Math.max(0, Math.min(scroller.contentHeight - scroller.height, point.y + height - scroller.height))
                            } else drawer.scheduleClose()
                        }
                        Component.onDestruction: if (activeFocus) drawer.focusedLinks -= 1
                        Accessible.role: Accessible.Button; Accessible.name: modelData
                        function activate() { drawer.navigate(destination); if (!drawer.pinned) drawer.closeMenu() }
                        Accessible.onPressAction: activate()
                        Keys.onReturnPressed: activate()
                        Keys.onSpacePressed: activate()
                        Keys.onDownPressed: drawer.moveSelection(1)
                        Keys.onUpPressed: drawer.moveSelection(-1)
                        Text {
                            id: linkText
                            text: link.modelData
                            anchors.top: parent.top
                            color: link.selected || hover.hovered || link.activeFocus ? Theme.primary : "#c3bdbb"
                            font.family: Theme.font; font.weight: Font.Light
                            font.pixelSize: drawer.compactHeight ? (link.index === 0 ? 28 : 26) : (link.index === 0 ? 40 : 34)
                            font.letterSpacing: -0.8
                            font.underline: link.activeFocus
                            Behavior on color { ColorAnimation { duration: 160 } }
                        }
                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                        MouseArea { anchors.fill: parent; onClicked: link.activate() }
                    }
                }
            }
        }
    }
}
