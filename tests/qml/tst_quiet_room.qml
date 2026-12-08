import QtQuick
import QtTest
import "../../qml"
TestCase {
    id: test
    name: "QuietRoom"
    when: windowShown
    visible: true
    width: 1000; height: 700
    property var backend: provider
    QtObject {
        id: provider
        property var currentSong: ({file:""})
        property string state: "pause"
        property var owners: ({})
        property var lyrics: []
        property bool lyricsSynced: true
        property real elapsed: 0
        signal statusChanged()
        signal spectrumFrame(var values)
        signal spectrumPulse(real value)
        function startSpectrum(owner) { owners[owner] = true }
        function stopSpectrum(owner) { delete owners[owner] }
    }
    QuietRoomView { id: room; anchors.fill: parent }
    SignalSpy { id: closed; target: room; signalName: "closed" }
    function init() { room.presentationActive = false; provider.state = "pause"; Theme.pageAnim = true; closed.clear() }
    function test_capture_lifecycle_and_silence() {
        room.presentationActive = true
        provider.state = "play"
        verify(provider.owners["quiet-room"] === true)
        provider.spectrumFrame([0.8,0.6,NaN,2,-1])
        compare(room.bands.length,5)
        compare(room.bands[2],0); compare(room.bands[3],1); compare(room.bands[4],0)
        verify(room.energy > 0)
        tryCompare(room,"energy",0,1000)
        provider.spectrumFrame([1,1])
        provider.state = "pause"
        compare(room.energy,0)
        verify(!provider.owners["quiet-room"])
        provider.state = "play"
        Theme.pageAnim = false
        verify(!provider.owners["quiet-room"])
        verify(!room.animationRunning)
        Theme.pageAnim = true
        room.presentationActive = false
        verify(!provider.owners["quiet-room"])
    }
    function test_punch_attacks_decay_and_clear() {
        room.presentationActive = true
        provider.state = "play"
        provider.spectrumFrame([0,0,0,0,0,0,0])
        provider.spectrumFrame([0.8,0.8,0.8,0.8,0.8,0.8,0.8])
        provider.spectrumPulse(1)
        verify(room.punch > 0.9)
        wait(250)
        verify(room.punch < 0.6)
        var decayed = room.punch
        provider.spectrumFrame([0.8,0.8,0.8,0.8,0.8,0.8,0.8])
        verify(room.punch <= decayed)
        provider.state = "pause"
        compare(room.punch,0)
    }
    function test_sub_bass_drives_punch_upper_bass_drives_roll() {
        room.presentationActive = true
        provider.state = "play"
        provider.spectrumFrame(Array(28).fill(0))
        var upperBass = Array(28).fill(0)
        for (var i=4;i<10;i++) upperBass[i]=0.8
        provider.spectrumFrame(upperBass)
        compare(room.punch,0)
        wait(100)
        verify(room.middle > 0.7)
        var subBass = upperBass.slice()
        for (var j=0;j<4;j++) subBass[j]=0.8
        provider.spectrumFrame(subBass)
        provider.spectrumPulse(1)
        verify(room.punch > 0.9)
        provider.state = "pause"
    }
    function test_tonal_breathing_is_separate_from_bass_and_treble() {
        room.clearSignal()
        var bass = Array(28).fill(0)
        for (var i=0;i<4;i++) bass[i]=1
        for (var j=0;j<20;j++) room.updateTonal(bass,0.008)
        compare(room.tonalStrength,0)
        var melody = Array(28).fill(0)
        for (var k=9;k<19;k++) melody[k]=0.8
        room.updateTonal(melody,0.008)
        compare(room.tonalStrength,0)
        for (var n=0;n<20;n++) room.updateTonal(melody,0.008)
        verify(room.tonalStrength > 0.7)
        var high = Array(28).fill(0)
        for (var h=19;h<28;h++) high[h]=1
        for (var r=0;r<100;r++) room.updateTonal(high,0.008)
        verify(room.tonalStrength < 0.01)
        room.clearSignal()
        compare(room.tonalStrength,0)
        compare(room.previousTonalBands.length,0)
    }
    function test_lyrics_seek_missing_and_compact_bounds() {
        room.presentationActive = true
        provider.lyricsSynced = true
        provider.lyrics = [{t:1,line:"Previous"},{t:5,line:"Current"}]
        provider.elapsed = 5
        provider.statusChanged()
        compare(room.currentLyric,1)
        compare(findChild(room,"quietRoomActiveLyric").text,"Current")
        provider.elapsed = 2
        provider.statusChanged()
        compare(room.currentLyric,0)
        provider.lyricsSynced = false
        provider.statusChanged()
        compare(room.currentLyric,-1)
        provider.lyricsSynced = true
        provider.lyrics = [{t:0,line:Array(100).fill("long").join(" ")}]
        test.width = 720; test.height = 480
        wait(20)
        var column = findChild(room,"quietRoomLyrics")
        verify(column.y + column.height <= room.height)
        provider.lyrics = []
        compare(room.currentLyric,-1)
        verify(!column.visible)
        test.width = 1000; test.height = 700
    }
    function test_lyric_crawl_and_interruption() {
        room.presentationActive = true
        var crawl = findChild(room,"quietRoomLyrics")
        crawl.reset()
        crawl.present(0,"","First",true)
        verify(!crawl.transitioning)
        crawl.present(1,"First","Second",true)
        verify(crawl.transitioning)
        wait(130)
        verify(crawl.progress > 0 && crawl.progress < 1)
        compare(crawl.departingText,"First")
        crawl.present(2,"Second","Third",true)
        tryCompare(crawl,"progress",1,600)
        compare(crawl.currentText,"Third")
        crawl.present(0,"","First",false)
        verify(!crawl.transitioning)
        compare(crawl.progress,1)
        crawl.present(1,"First","Second",true)
        Theme.pageAnim = false
        compare(crawl.progress,1)
        verify(!crawl.transitioning)
        Theme.pageAnim = true
        crawl.reset()
    }
    function test_return_and_cover_geometry() {
        room.presentationActive = true
        var cover = findChild(room,"quietRoomCover")
        verify(cover.width === cover.height)
        verify(cover.x >= 0 && cover.y >= 0)
        mouseClick(room,room.width/2,room.height/2)
        compare(closed.count,1)
        keyClick(Qt.Key_Escape)
        compare(closed.count,2)
    }
}
