import QtQuick
import QtQuick.Window
import QtTest
import "../../qml"

// SPEC 2026-11-17: accepted E1 page supersedes drawer query-history dropdown.
// Compose the same field, page, and overlays as Main.qml; use actual pointer/key input.
TestCase {
    id: testCase
    name: "HostedNavigationSearch"
    when: windowShown
    visible: true
    width: 1440; height: 960
    onWidthChanged: if (Window.window) Window.window.width = width
    onHeightChanged: if (Window.window) Window.window.height = height
    property var backend: provider
    property bool searchOpen: false
    property var played: []
    property string destination: ""
    property int outsideClicks: 0
    property int playCount: 0
    property int artistCount: 0
    QtObject {
        id: provider
        property var recentSearches: [{kind:"song",file:"recent.flac",title:"Recent song",artist:"Artist"}]
        property var searchHistory: []
        property bool libraryReady: true
        property var likedFiles: []
        signal quickSearchReady(string query, var result)
        signal quickSearchFailed(string query, int serial, string reason)
        signal artistBioReady(string artist, var info)
        signal artistPortraitsReady(var keys)
        signal lyricsIndexChanged()
        function requestQuickSearch(query, serial) {
            var song = {file:"test.flac",title:"A matching song",artist:"Artist",album:"Album",duration:180}
            quickSearchReady(query,{serial:serial,hits:[song],suggestions:[],albums:[],artists:[]})
        }
        function requestArtistBio(name) { artistBioReady(name,{}) }
        function playSearchSong(song) { testCase.playCount++; testCase.played=[song.file]; return true }
        function rememberSearchMedia(item) {}
    }
    MouseArea {
        x:1000; y:500; width:100; height:100
        onClicked: testCase.outsideClicks++
    }
    Item {
        id: searchRoom
        anchors.fill: parent
        z:45; visible:testCase.searchOpen; enabled:visible
        SignalHeader {
            id: header
            anchors.fill: parent
            fieldHost: top.fieldHost
            onDismissDrawer: testCase.dismissOverlays()
            onActivated: testCase.searchOpen=true
            onOpenArtist: (name, path) => { testCase.artistCount++; testCase.destination=name }
            onSongPlayed: testCase.closeSearch()
            onDismiss: testCase.closeSearch()
        }
    }
    NavigationDrawer {
        id: drawer
        anchors.fill: parent; z:60
        showSearchSlot:false
        dismissalArea:testCase
        onDismissRequested:testCase.dismissOverlays()
        onMenuOpenChanged:if(menuOpen) top.close()
        onNavigate:destination => testCase.destination=destination
    }
    TopSearchOverlay {
        id:top
        anchors.fill:parent; z:65
        inputOwner:header
        pageActive:testCase.searchOpen
        dismissalArea:testCase
        onRevealed:drawer.closeMenu()
        onDismissRequested:testCase.dismissOverlays()
    }
    function dismissOverlays() { header.releaseField(); drawer.closeMenu(); top.close() }
    function closeSearch() { testCase.searchOpen=false; dismissOverlays() }
    function init() {
        width=1440; height=960
        closeSearch(); header.query=""; played=[]; destination=""; playCount=0; artistCount=0
        provider.recentSearches=[{kind:"song",file:"recent.flac",title:"Recent song",artist:"Artist"}]
        mouseMove(testCase,1100,700); wait(300)
    }
    function beginSearch() {
        top.reveal(); header.focusSearch()
        tryCompare(header,"fieldHasFocus",true)
        compare(searchOpen,true)
        keyClick(Qt.Key_M); compare(header.query,"m")
        header.query="matching"
        tryVerify(function(){return findSong(header,"test.flac")!==null})
        var engine=findChild(header,"searchEngine")
        tryCompare(engine,"searchPending",false)
        tryCompare(engine,"stale",false)
        wait(300) // Wait for the hosted field's position animation before pointer input.
    }
    function findSong(item,file) {
        if(item.visible && item.kind === "song" && item.modelData && item.modelData.file === file && typeof item.activate === "function") return item
        for(var child of item.children || []) { var found=findSong(child,file); if(found) return found }
        return null
    }
    function findDestination(item,name) {
        if(item.destination === name) return item
        for(var child of item.children || []) { var found=findDestination(child,name); if(found) return found }
        return null
    }
    function test_first_outside_click_only_dismisses_navigation() {
        drawer.openMenu();drawer.pinned=true;wait(300)
        var before=outsideClicks
        mouseClick(testCase,1050,550)
        compare(outsideClicks,before);tryCompare(drawer,"menuOpen",false)
        mouseClick(testCase,1050,550);compare(outsideClicks,before+1)
    }
    function test_outside_click_dismisses_pinned_menu() {
        drawer.openMenu();drawer.pinned=true;wait(300)
        mouseClick(testCase,1100,400)
        tryCompare(drawer,"menuOpen",false);compare(drawer.pinned,false)
    }
    function test_outside_search_click_retains_query_and_results_data() {
        return [{tag:"desktop",w:1440,h:960},{tag:"compact",w:720,h:480}]
    }
    function test_outside_search_click_retains_query_and_results(data) {
        width=data.w; height=data.h
        beginSearch();mouseClick(testCase,width-90,height-60)
        tryCompare(top,"shown",false)
        compare(header.fieldHasFocus,false); compare(playCount,0)
        compare(searchOpen,true);compare(header.query,"matching")
        verify(findSong(header,"test.flac").visible)
    }
    function test_artist_activation_once_data() {
        return [{tag:"pointer",keyboard:false},{tag:"keyboard",keyboard:true}]
    }
    function test_artist_activation_once(data) {
        provider.recentSearches=[{kind:"artist",name:"Artist",path:""}]
        beginSearch()
        var row=findChild(header,"recentSearchItem")
        verify(row!==null)
        if(data.keyboard) { row.forceActiveFocus(); keyClick(Qt.Key_Return) }
        else mouseClick(row,40,40)
        compare(artistCount,1);compare(destination,"Artist");compare(playCount,0)
        compare(searchOpen,false)
    }
    function test_drag_does_not_dismiss_editing() {
        beginSearch()
        mousePress(testCase,width-90,height-60)
        mouseMove(testCase,width-90,height-160,50)
        mouseRelease(testCase,width-90,height-160)
        verify(top.shown);verify(header.fieldHasFocus);compare(playCount,0)
    }
    function test_recent_media_stays_visible_while_results_update() {
        beginSearch()
        verify(findSong(header,"recent.flac").visible)
        verify(findSong(header,"test.flac").visible)
        header.query="another";wait(250)
        verify(findSong(header,"recent.flac").visible)
        compare(played.length,0)
    }
    function test_recent_song_can_be_played_after_reopening_search() {
        beginSearch()
        var song=findSong(header,"test.flac")
        mouseClick(song,80,32);tryCompare(testCase,"played",["test.flac"])
        compare(searchOpen,false)
        top.reveal();header.focusSearch();wait(300)
        var recent=findSong(header,"recent.flac")
        verify(recent!==null);mouseClick(recent,40,40)
        tryCompare(testCase,"played",["recent.flac"])
        compare(searchOpen,false)
    }
    function test_page_geometry_stays_fixed_when_field_folds() {
        beginSearch()
        var row=findSong(header,"test.flac")
        var before=row.mapToItem(testCase,0,0);var w=row.width
        dismissOverlays();wait(300)
        compare(row.mapToItem(testCase,0,0),before);compare(row.width,w)
        top.reveal();header.focusSearch();wait(300)
        compare(row.mapToItem(testCase,0,0),before);compare(row.width,w)
    }
    function test_blank_space_inside_menu_dismisses() {
        drawer.openMenu();drawer.pinned=true;wait(300)
        mouseClick(testCase,350,850);tryCompare(drawer,"menuOpen",false)
    }
    function test_directory_option_receives_its_click() {
        drawer.openMenu();wait(300)
        var albums=findDestination(drawer,"albums");verify(albums!==null)
        mouseClick(albums,80,20);compare(destination,"albums");compare(played.length,0)
    }
    function test_inside_search_keeps_field_open() {
        beginSearch();mouseClick(top.fieldHost,100,22);wait(30)
        verify(top.shown);verify(header.fieldHasFocus);verify(searchOpen);compare(drawer.menuOpen,false)
    }
    function test_hosted_field_works_while_page_starts_hidden() {
        compare(searchRoom.visible,false);beginSearch()
        compare(searchRoom.visible,true);verify(findSong(header,"test.flac").visible)
        closeSearch();wait(300);top.reveal();header.focusSearch()
        tryCompare(header,"fieldHasFocus",true);compare(header.query,"matching")
    }
    function test_compact_pointer_can_play_result_with_field_open() {
        width=720;height=480;wait(30);beginSearch()
        var row=findSong(header,"test.flac")
        var point=row.mapToItem(testCase,80,32)
        verify(point.y>64 && point.y<height)
        mouseClick(testCase,point.x,point.y)
        tryCompare(testCase,"played",["test.flac"]);compare(searchOpen,false);compare(playCount,1)
    }
    function test_result_keyboard_activation_plays_exact_song() {
        beginSearch();var row=findSong(header,"test.flac")
        row.forceActiveFocus();tryCompare(row,"activeFocus",true)
        keyClick(Qt.Key_Return)
        tryCompare(testCase,"played",["test.flac"]);compare(searchOpen,false);compare(playCount,1)
    }
    function test_compact_search_is_independent_of_scrolled_navigation() {
        width=720;height=480;wait(30);drawer.openMenu();wait(300)
        var scroll=findChild(drawer,"navigationScroller")
        scroll.contentY=scroll.contentHeight-scroll.height
        top.reveal();header.focusSearch();wait(300)
        compare(drawer.menuOpen,false)
        var point=top.fieldHost.mapToItem(testCase,0,0)
        verify(point.y>=0 && point.y+top.fieldHost.height<=132)
    }
    function test_keyboard_destination_focus_holds_and_scrolls_into_view() {
        width=720;height=480;wait(30);drawer.openMenu();wait(300)
        var settings=findDestination(drawer,"settings");verify(settings!==null)
        settings.forceActiveFocus();wait(50)
        var scroll=findChild(drawer,"navigationScroller")
        var point=settings.mapToItem(scroll,0,0)
        verify(point.y>=0 && point.y+settings.height<=scroll.height+1)
        mouseMove(testCase,700,200);wait(350)
        verify(drawer.menuOpen);compare(drawer.focusedLinks,1)
        drawer.closeMenu();wait(20);compare(drawer.focusedLinks,0)
    }
    function test_compact_recent_media_is_reachable_by_keyboard() {
        width=720;height=480;wait(30);top.reveal();header.focusSearch();wait(300)
        var recent=findSong(header,"recent.flac");verify(recent!==null)
        recent.forceActiveFocus();wait(30)
        var point=recent.mapToItem(testCase,0,0)
        verify(point.y>=88 && point.y+recent.height<=height)
        keyClick(Qt.Key_Return);tryCompare(testCase,"played",["recent.flac"])
    }
}
