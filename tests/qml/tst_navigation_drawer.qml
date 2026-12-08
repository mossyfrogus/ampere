import QtQuick
import QtTest
import "../../qml"
TestCase {
    id: testCase
    name: "NavigationDrawerBehavior"
    when: windowShown
    visible: true; width: 1440; height: 960
    NavigationDrawer { id: drawer; anchors.fill: parent }
    Item {
        x: 80; y: 820; width: 150; height: 30; z: -1
        HoverHandler { id: pageLinkHover }
    }
    function test_closed_menu_preserves_page_link_hover() {
        mouseMove(testCase,110,830)
        compare(drawer.menuOpen,false)
        compare(pageLinkHover.hovered,true)
        mouseMove(testCase,40,830)
        compare(drawer.menuOpen,true)
        mouseMove(testCase,600,830)
        tryCompare(drawer,"menuOpen",false)
        mouseMove(testCase,110,830)
        compare(pageLinkHover.hovered,true)
    }
    SignalSpy { id: navigation; target: drawer; signalName: "navigate" }
    function test_arrow_selection_and_mouse_exit() {
        navigation.clear()
        drawer.openMenu()
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
        compare(navigation.count, 1); compare(navigation.signalArguments[0][0], "now")
        compare(drawer.menuOpen, false)
        drawer.openMenu(); keyClick(Qt.Key_Up); keyClick(Qt.Key_Enter)
        compare(navigation.signalArguments[1][0], "settings")
        mouseMove(testCase,40,20); keyClick(Qt.Key_Down)
        mouseMove(testCase,600,20); tryCompare(drawer,"menuOpen",false,450)
    }
    property int albumClicks: 0
    MouseArea { x: testCase.width * .05; y: 600; width: 200; height: 180; z: -1; onClicked: testCase.albumClicks++ }
    function test_album_gutter_does_not_intercept() {
        albumClicks=0
        mouseMove(testCase, testCase.width*.05+4, 620)
        compare(drawer.menuOpen,false)
        mouseClick(testCase,testCase.width*.05+4,620)
        compare(albumClicks,1)
        compare(drawer.menuOpen,false)
        mouseMove(testCase,20,620);compare(drawer.menuOpen,true)
    }
    function init() { drawer.closeMenu(); drawer.searchFocused = false; mouseMove(testCase, 600, 20); wait(300) }
    function test_immediate_exit_and_reentry() {
        mouseMove(testCase, 40, 10); compare(drawer.menuOpen, true)
        mouseMove(testCase, 600, 20); tryCompare(drawer,"menuOpen",false,50)
        mouseMove(testCase, 40, 220); compare(drawer.menuOpen, true)
        mouseMove(testCase, 600, 20); tryCompare(drawer, "menuOpen", false, 400)
    }
    function test_separate_open_close_boundaries() {
        testCase.width = 2560
        wait(20)
        compare(drawer.activationWidth, 116)
        verify(drawer.retentionWidth > 240 && drawer.retentionWidth <= 245)
        mouseMove(testCase, 170, 700); wait(300); compare(drawer.menuOpen, false)
        mouseMove(testCase, 115, 700); compare(drawer.menuOpen, true)
        mouseMove(testCase, 230, 700); wait(300); compare(drawer.menuOpen, true)
        mouseMove(testCase, 250, 700); tryCompare(drawer,"menuOpen",false,50)
        tryCompare(drawer, "menuOpen", false, 300)
        mouseMove(testCase, 230, 700); wait(300); compare(drawer.menuOpen, false)
        testCase.width = 1440
    }
    function test_stationary_pointer_over_links() {
        drawer.showSearchSlot = false
        mouseMove(testCase, 40, 370)
        compare(drawer.menuOpen, true)
        for (var i = 0; i < 12; ++i) {
            wait(100)
            compare(drawer.menuOpen, true, "Stationary pointer must keep menu open")
        }
        mouseMove(testCase, 180, 370)
        for (var j = 0; j < 12; ++j) {
            wait(100)
            compare(drawer.menuOpen, true, "Retention must work over link hitboxes")
        }
        mouseMove(testCase, 600, 370)
        tryCompare(drawer, "menuOpen", false, 450)
        drawer.showSearchSlot = true
    }
    function test_pin_and_focus_hold() {
        mouseClick(testCase, 15, 20); compare(drawer.pinned, true)
        mouseMove(testCase, 600, 20); wait(350); compare(drawer.menuOpen, true)
        drawer.closeMenu(); drawer.searchFocused = true; compare(drawer.menuOpen,true)
        wait(350); compare(drawer.menuOpen,true)
        mouseMove(testCase, 600, 300); wait(20); drawer.searchFocused = false; tryCompare(drawer,"menuOpen",false,400)
    }
    function test_compact_trigger_and_content() {
        testCase.width=720; testCase.height=480;wait(20)
        compare(drawer.activationWidth,16)
        mouseMove(testCase, 15,450);compare(drawer.menuOpen,true)
        var scroll=findChild(drawer,"navigationScroller");verify(scroll.contentHeight>scroll.height)
        testCase.width=1440;testCase.height=960
    }
}
