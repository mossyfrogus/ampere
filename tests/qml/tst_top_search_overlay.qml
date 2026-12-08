import QtQuick
import QtQuick.Window
import QtTest
import "../../qml"
TestCase {
    id: testCase
    name: "TopSearchBehavior"
    when: windowShown
    visible: true; width: 1440; height: 960
    onWidthChanged: if (Window.window) Window.window.width = width
    onHeightChanged: if (Window.window) Window.window.height = height
    property var backend: provider
    property bool searchOpen: false
    property int backRequests: 0
    property string played: ""
    QtObject {
        id: provider
        property var searchHistory: []
        property var recentSearches: [{kind:"song",file:"aurora.flac",title:"Aurora",artist:"Artist"}]
        property bool libraryReady: true
        property var likedFiles: []
        signal quickSearchReady(string query, var result)
        signal quickSearchFailed(string query, int serial, string reason)
        signal artistBioReady(string artist, var info)
        signal lyricsIndexChanged()
        function requestQuickSearch(query, serial) { quickSearchReady(query,{serial:serial,hits:[],suggestions:[],albums:[],artists:[],best:null}) }
        function requestArtistBio(name) { artistBioReady(name,{}) }
        function playSearchSong(song) { testCase.played=song.file;return true }
    }
    Item {
        anchors.fill: parent; visible: testCase.searchOpen; z:45
        SignalHeader {
            id: header; anchors.fill: parent
            fieldHost: top.fieldHost
            maximumHistoryHeight: Math.min(340, height-170)
            onActivated: testCase.searchOpen=true
            onBackRequested: testCase.backRequests++
            onDismissDrawer: top.close()
            onSongPlayed: { testCase.searchOpen=false;top.close() }
        }
    }
    NavigationDrawer {
        id: drawer; anchors.fill: parent; z:60
        showSearchSlot: false
        onMenuOpenChanged: if (menuOpen) top.close()
    }
    TopSearchOverlay {
        id: top; anchors.fill: parent; z:65
        inputOwner: header; dismissalArea: testCase
        pageActive: testCase.searchOpen
        onRevealed: drawer.closeMenu()
        onDismissRequested: close()
    }
    function init() {
        width=1440;height=960
        top.close();drawer.closeMenu();header.query="";searchOpen=false;backRequests=0;played=""
        mouseMove(testCase,1300,700);wait(300)
    }
    function test_hover_reveals_and_leaving_folds() {
        mouseMove(testCase,720,12);compare(top.shown,true)
        mouseMove(testCase,1300,700);wait(130);compare(top.shown,true)
        tryCompare(top,"shown",false,400)
    }
    function test_focus_holds_and_outside_retains_search_page() {
        mouseMove(testCase,720,12);wait(260)
        mouseClick(top.fieldHost,100,22);tryCompare(header,"fieldHasFocus",true)
        for (var key of [Qt.Key_A,Qt.Key_U,Qt.Key_R,Qt.Key_O,Qt.Key_R,Qt.Key_A]) keyClick(key)
        wait(220)
        compare(header.query,"aurora")
        mouseMove(testCase,1300,700);wait(350);verify(top.shown)
        mouseClick(testCase,1300,700);tryCompare(top,"shown",false)
        compare(searchOpen,true);compare(header.query,"aurora")
    }
    function test_esc_from_field_requests_hierarchy_back() {
        top.reveal();header.focusSearch();wait(300)
        keyClick(Qt.Key_Escape);compare(backRequests,1)
    }
    function test_compact_recent_media_and_field_stay_inside_window() {
        width=720;height=580;wait(30)
        top.reveal();header.focusSearch();wait(300)
        var field=top.fieldHost.mapToItem(testCase,0,0)
        verify(field.x>=0 && field.x+top.fieldHost.width<=width)
        // Accepted E1 uses recent media, not a dropdown of raw query strings.
        var recent=findChild(header,"recentSearchItem")
        verify(recent!==null)
        recent.forceActiveFocus();wait(30)
        var p=recent.mapToItem(testCase,0,0)
        verify(p.y>=88 && p.y+recent.height<=height)
        mouseClick(recent,40,40);tryCompare(testCase,"played","aurora.flac")
        compare(searchOpen,false);compare(top.shown,false)
    }
    function test_search_and_navigation_do_not_open_each_other() {
        drawer.openMenu();verify(drawer.menuOpen)
        top.reveal();compare(drawer.menuOpen,false)
        header.focusSearch();wait(30);verify(top.shown);compare(drawer.menuOpen,false)
        drawer.openMenu();compare(top.shown,false);compare(header.fieldHasFocus,false)
    }
}
