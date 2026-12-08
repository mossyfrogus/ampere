import "../../qml"
import QtQuick
import QtTest

TestCase {
    id: testCase
    name: "TextMotion"
    when: windowShown
    visible: true
    width: 680
    height: 955

    Rectangle { anchors.fill: parent; color: "#161719" }

    property var backend: provider

    QtObject {
        id: provider
        signal songChanged()
        signal statusChanged()
        signal waveformChanged()
        property bool beaconBusy: false
        property bool beaconRestoring: false
        property var currentSong: ({ file: "", title: "A very long song title that needs enough room to reveal the complete recording name", artist: "Artist", album: "Album" })
        property var likedFiles: []
        property var dislikedFiles: []
        property var lyrics: Array.from({length: 24}, (_, i) => ({t: i * 10, line: "Lyric line " + i + " — a complete readable thought"}))
        property var queue: []
        property int queuePos: 0
        property int queueRemainingCount: 0
        property int visibleQueuePlayPos: 0
        property real elapsed: 40
        property real duration: 200
        property int volume: 80
        property int liveKbps: 0
        property string state: "play"
        property string audioInfo: "FLAC"
        property string contextShuffleMode: "off"
        property bool lyricsSynced: true
        property bool repeat: false
        property bool single: false
        property bool autoplayOn: false
        property bool djOn: false
        property bool smartMixOn: false

        property int radiosStarted: 0
        function startBeaconRadio() { radiosStarted++ }
        function artistPath() { return "" }
        function songStory() { return null }
        function trackChapters() { return [] }
        function requestSeek() {}
        function requestVolume() {}
        function requestPlayPause() {}
        function requestPrevious() {}
        function requestNext() {}
        function requestCycleRepeat() {}
        function cycleContextShuffle() {}
        function toggleLike() {}
        function toggleDislike() {}
        function playPosition() {}
    }

    GalleryNowPlayingView {
        id: gallery
        parent: testCase
        anchors.fill: parent
        active: true
        lyricsOpen: true
        windowGeometryChanging: true
    }


    Marquee {
        id: sample
        visible: true
        width: 160; height: 30
        text: "A long recording title with a complete ending"
    }

    function test_marquee_quick_return() {
        Theme.pageAnim = true
        sample.visible = true
        sample.text = "A long recording title with a complete ending"
        const text = findChild(sample, "marqueeText")
        wait(50)
        sample.width = text.implicitWidth - 40
        wait(50)
        sample.resetScroll()
        // Stay still through the old start time, then complete the new cycle.
        wait(2250)
        compare(text.x, 0, "The title rests longer before scrolling")
        compare(sample.startPause + sample.readingDuration + sample.endPause + 300, 16054)
        compare(sample.readingDuration, Math.round(1500 / 0.85))
        compare(sample.endPause, 3000)
        wait(sample.startPause + sample.readingDuration + sample.endPause - 2350)
        verify(text.x < -35, "The ending remains readable before returning")
        wait(550)
        compare(text.x, 0, "Return finishes within 450ms and holds the beginning")
        sample.width = 160
    }

    function test_marquee_restart() {
        Theme.pageAnim = true
        sample.width = 160
        sample.text = "A long recording title with a complete ending"
        const text = findChild(sample, "marqueeText")
        wait(50)
        wait(sample.startPause + 250)
        verify(text.x < 0)
        sample.text = "Another long recording title with a different ending"
        wait(50)
        compare(text.x, 0)
        wait(sample.startPause + 200)
        verify(text.x < 0)
        sample.width = 2000
        wait(50)
        compare(text.x, 0)
        sample.width = 160
        wait(sample.startPause + 200)
        verify(text.x < 0)
        Theme.pageAnim = false
        compare(text.x, 0)
        Theme.pageAnim = true
    }

    function test_lyrics_whole_top_row() {
        const list = findChild(gallery, "galleryLyricList")
        list.positionViewAtBeginning()
        wait(30)
        const line = list.itemAtIndex(0)
        verify(line !== null)
        list.contentY = line.y + 20
        wait(30)
        compare(line.opacity, 0)
        list.contentY = line.y
        wait(30)
        compare(line.opacity, 1)
    }

    function test_responsive_title() {
        for (const size of [[1440, 960, "desktop"], [720, 580, "compact"]]) {
            testCase.width = size[0]; testCase.height = size[1]
            sample.visible = false
            gallery.recomputeLyrics()
            wait(400)
            const list = findChild(gallery, "galleryLyricList")
            list.contentY = 20
            wait(30)
            const title = findChild(gallery, "galleryTitleMarquee")
            verify(title.width > 0)
            verify(title.overflow > 0)
        }
    }
}
