import QtQuick
import QtQuick.Controls.Basic
import QtTest
import "../../qml"

TestCase {
    id: testCase
    name: "SettingsResets"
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
        property bool audioBusy:false
        function settingsWritesBusy() { return audioBusy }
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
    SettingsView { id: view; anchors.fill: parent }
    SettingsToggle { id: testToggle; x:1100;y:700;text:"Test toggle";on:false;onToggledByUser:value=>on=value }
    SettingsHelp { id: testHelp; x:1200;y:700;explanation:"A short description.";owner:view }
    SettingsSlider { id: testPercent;x:1000;y:800;width:250;from:0;to:150;defaultValue:100;value:100;unit:"%";editablePercent:true;onEdited:value=>testPercent.value=value }
    function init() {
        Theme.advancedSettings=true
        view.chooseCategory("playback")
        provider.audioBusy=false
        provider.rgPreamp=0;provider.rgMissingPreamp=0
        view.pendingPreamp=0;view.pendingMissing=0
    }
    function test_autoplay_reset_enables_default() {
        provider.autoplayOn = false
        view.resetController.resetOne("autoplay")
        compare(provider.autoplayOn, true)
    }

    function test_singleSettingIsIsolated() {
        provider.gaplessEnabled=false;provider.albumGaplessEnabled=false
        view.resetController.resetOne("gapless")
        compare(provider.gaplessEnabled,true)
        compare(provider.albumGaplessEnabled,false)
    }
    function test_smartPagePreservesPlaybackAndTheme() {
        Theme.textScale=1.3;provider.configuredCrossfade=9
        provider.smartShuffleOptions={genreVariety:3,musicalSimilarity:3,recommendationAmount:3,familiarity:3}
        view.resetController.resetPage("smart")
        verify(view.defaultsSelected);compare(provider.configuredCrossfade,9);compare(Theme.textScale,1.3)
    }
    function test_globalIsConfirmedAndCancelDoesNothing() {
        Theme.albumColors=false;provider.configuredCrossfade=9
        view.requestReset("all")
        var dialog=findChild(view,"settingsResetDialog")
        verify(dialog.opened || dialog.visible)
        dialog.reject()
        compare(Theme.albumColors,false);compare(provider.configuredCrossfade,9)
        view.requestReset("all")
        dialog.reset()
        compare(Theme.albumColors,true);compare(provider.configuredCrossfade,4)
        compare(provider.replayGain,"track");verify(Theme.advancedSettings)
    }
    function test_normalizationWaitsForAudioWrites() {
        provider.rgPreamp=4;provider.rgMissingPreamp=-3;provider.audioBusy=true
        view.resetController.resetAll()
        verify(view.resetController.busy)
        wait(150);compare(provider.rgPreamp,4)
        provider.audioBusy=false
        tryCompare(provider,"rgPreamp",0,500)
        tryCompare(view.resetController,"busy",false,500)
        compare(provider.rgMissingPreamp,0)
    }
    function test_sliderResetKeepsExplicitApply() {
        provider.rgPreamp=3;view.pendingPreamp=7
        view.resetController.resetOne("preamp")
        compare(view.pendingPreamp,0);compare(provider.rgPreamp,3)
    }
    function test_peqAndLibraryAreNotResetTargets() {
        var count=provider.writes
        view.resetController.resetPage("eq");view.resetController.resetPage("library")
        view.resetController.resetOne("unknown")
        compare(provider.writes,count)
        compare(view.resetController.pages.eq,undefined)
    }
}
