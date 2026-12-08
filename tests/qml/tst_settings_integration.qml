import QtQuick
import QtQuick.Controls.Basic
import QtTest
import "../../qml"

TestCase {
    id: testCase
    name: "SettingsIntegration"
    when: windowShown
    visible: true
    width: 1440; height: 960
    property var backend: provider
    QtObject {
        id: provider
        property var smartShuffleOptions: ({genreVariety:0,musicalSimilarity:1,recommendationAmount:1,familiarity:0})
        function setSmartShuffleOptions(v) { writes++;smartShuffleOptions=v }
        property string gapPauseStatus: ""
        property bool gaplessEnabled: true
        property bool albumGaplessEnabled: true
        property bool albumCrossfadeEnabled: false
        function setGaplessEnabled(v) { writes++;gaplessEnabled=v }
        function setAlbumGaplessEnabled(v) { writes++;albumGaplessEnabled=v }
        function setAlbumCrossfadeEnabled(v) { writes++;albumCrossfadeEnabled=v }
        property int configuredCrossfade: 3
        property int crossfade: 3
        property real rgPreamp: 0
        property real rgMissingPreamp: 0
        property string replayGain: "off"
        property bool autoplayOn: false
        property string version: "test"
        property var artColors: []
        property int writes: 0
        signal databaseUpdated()
        signal libraryStatsChanged()
        function stats() { return {songs:10,albums:2,artists:1} }
        function requestLibrarySummary() {}
        function setPlainCrossfade(v) { writes++;configuredCrossfade=v;crossfade=v }
        function setReplayGain(v) { writes++;replayGain=v }
        function setAutoplayOn(v) { writes++;autoplayOn=v }
        function applyNormalization(a,b) { writes++;rgPreamp=a;rgMissingPreamp=b }
        function updateDatabase() { writes++ }
        function clearCaches() { writes++ }
    }
    function test_shuffleOptionsReachBackend() {
        provider.setSmartShuffleOptions({genreVariety:0,musicalSimilarity:1,recommendationAmount:1,familiarity:0})
        verify(view.defaultsSelected)
        view.setShuffleOption("genreVariety", 3)
        compare(provider.smartShuffleOptions.genreVariety, 3)
        compare(provider.smartShuffleOptions.musicalSimilarity, 1)
        verify(!view.defaultsSelected)
    }
    SettingsView { id: view; anchors.fill: parent }
    SettingsToggle { id: testToggle; x:1100;y:700;text:"Test toggle";on:false;onToggledByUser:value=>on=value }
    SettingsHelp { id: testHelp; x:1200;y:700;explanation:"A short description.";owner:view }
    SettingsSlider { id: testPercent;x:1000;y:800;width:250;from:0;to:150;defaultValue:100;value:100;unit:"%";editablePercent:true;onEdited:value=>testPercent.value=value }
    function test_01NoAudioMutationOnLoadAndDepth() {
        wait(50)
        compare(provider.writes,0)
        compare(provider.crossfade,3)
        compare(provider.replayGain,"off")
        Theme.advancedSettings=true
        view.chooseCategory("experience")
        Theme.advancedSettings=false
        view.chooseCategory("playback")
        compare(provider.writes,0)
    }
    function test_02ToggleExplicitInput() {
        testToggle.on=false
        mouseClick(testToggle)
        compare(testToggle.on,true)
    }
    function test_03HelpPinClosesOnCategoryLeave() {
        mouseClick(testHelp)
        compare(view.pinnedHelp,testHelp)
        view.chooseCategory("experience")
        compare(view.pinnedHelp,null)
    }
    function test_04SimpleLeavesAdvancedCategory() {
        Theme.advancedSettings=true
        view.chooseCategory("smart")
        Theme.advancedSettings=false
        compare(view.activeCategory,"playback")
    }
    function test_08InitialFoldShowsWholeRowsButScrollingRemainsNormal() {
        testCase.width=1440; testCase.height=1200
        Theme.advancedSettings=true
        view.chooseCategory("playback")
        wait(500)
        var row=findChild(view,"settingsRow_Autoplay")
        var scroller=findChild(view,"settingsScroller")
        verify(row!==null && scroller!==null)
        testCase.height=Math.ceil(row.mapToItem(view,0,0).y+row.height-10)
        wait(0)
        compare(scroller.contentY,0)
        compare(row.opacity,0)
        scroller.contentY=20
        wait(0)
        compare(row.opacity,1)
        verify(row.enabled)
        scroller.contentY=0
        testCase.height=960
    }
    function test_07DepthControlsKeepTheirGeometry() {
        view.chooseCategory("playback")
        var advanced=findChild(view,"settingsDepthAdvanced")
        var simple=findChild(view,"settingsDepthSimple")
        verify(advanced!==null && simple!==null)
        for (var w of [1440,720]) {
            testCase.width=w
            Theme.advancedSettings=true
            wait(500)
            var before=advanced.mapToItem(view,0,0)
            var beforeSimple=simple.mapToItem(view,0,0)
            var width=advanced.width
            simple.clicked()
            wait(0)
            var after=advanced.mapToItem(view,0,0)
            compare(after.x,before.x)
            compare(after.y,before.y)
            compare(simple.mapToItem(view,0,0).y,beforeSimple.y)
            compare(advanced.width,width)
            compare(advanced.height,44)
            compare(simple.height,44)
        }
        testCase.width=1440
        Theme.advancedSettings=true
    }
    function test_06AlbumAndOrdinaryOptionsAreIndependent() {
        Theme.advancedSettings=true
        view.chooseCategory("playback")
        var normal=findChild(view,"gaplessPlaybackToggle")
        var album=findChild(view,"albumGaplessToggle")
        var fade=findChild(view,"albumCrossfadeToggle")
        verify(normal!==null && album!==null && fade!==null)
        compare(normal.on,true)
        compare(album.on,true)
        compare(fade.on,false)
        normal.clicked()
        compare(provider.gaplessEnabled,false)
        compare(provider.albumGaplessEnabled,true)
        fade.clicked()
        compare(provider.albumCrossfadeEnabled,true)
        compare(provider.configuredCrossfade,3)
        provider.gaplessEnabled=true
        provider.albumCrossfadeEnabled=false
    }
    function test_05PercentEntryKeepsLiveBindingAndEscape() {
        var input=findChild(testPercent,"settingsPercentReadout")
        verify(input!==null)
        testPercent.value=75
        mouseClick(input)
        keyClick(Qt.Key_A,Qt.ControlModifier)
        keyClick(Qt.Key_Backspace)
        keyClick(Qt.Key_Return)
        compare(testPercent.value,100)
        testPercent.value=65
        compare(input.text,"65 %")
        mouseClick(input)
        keyClick(Qt.Key_A,Qt.ControlModifier)
        keyClick(Qt.Key_9)
        keyClick(Qt.Key_Escape)
        compare(testPercent.value,65)
        compare(input.text,"65 %")
        testPercent.value=80
        compare(input.text,"80 %")
    }

    function test_09NavigationStaysWhileContentScrolls() {
        Theme.advancedSettings=true
        view.chooseCategory("playback")
        wait(50)
        var page=findChild(view,"settingsScroller")
        var nav=findChild(view,"settingsNavigation")
        var navScroll=findChild(view,"settingsNavigationScroller")
        var before=nav.mapToItem(view,0,0)
        verify(page.contentHeight>page.height)
        page.contentY=200
        wait(20)
        compare(nav.mapToItem(view,0,0).y,before.y)
        compare(navScroll.contentY,0)
        verify(page.contentY>0)
        view.chooseCategory("experience")
        compare(page.contentY,0)
    }
}
