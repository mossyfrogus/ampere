import QtQuick
import "."

// Circular GPU Quiet Room revision; authority: design/SPEC.md, 2026-11-23.
// Spectrum capture belongs to the backend. This view owns only presentation.
FocusScope {
    id: room
    signal closed()
    property bool presentationActive: false
    property bool resizeActive: false
    property bool navigationOpen: false
    property var bands: []
    property real frameTime: 0
    property int currentLyric: -1
    property real lastLyricElapsed: -1
    function recomputeLyrics() {
        var lines = backend.lyrics || []
        var cursor = -1
        if (backend.lyricsSynced) {
            var elapsed = backend.elapsed + 0.3
            for (var i = 0; i < lines.length; ++i) {
                if (lines[i].t <= elapsed) cursor = i
                else break
            }
        }
        var jumped = lastLyricElapsed >= 0 && Math.abs(backend.elapsed - lastLyricElapsed) > 1.5
        currentLyric = cursor
        lyricMoment.present(cursor, lyricLine(cursor - 1), lyricLine(cursor), !jumped)
        lastLyricElapsed = backend.elapsed
    }
    function lyricLine(index) {
        var lines = backend.lyrics || []
        return index >= 0 && index < lines.length ? (lines[index].line || "· · ·") : ""
    }
    readonly property real coverSize: Math.min(width * 0.45, height * 0.45, 540)
    readonly property bool reactive: presentationActive && Theme.pageAnim && backend.state === "play"
    readonly property bool animationRunning: motionClock.running
    property real phase: 0
    property real punch: 0
    property real tonalStrength: 0
    property real tonalColor: 0.5
    property var previousTonalBands: []
    // Causal sustained-midrange proxy, not instrument or melody extraction.
    function updateTonal(values, seconds) {
        var sum = 0, weighted = 0, count = 0
        for (var i = 9; i < Math.min(19, values.length); ++i) {
            var persistent = Math.min(values[i], previousTonalBands[i] || 0)
            sum += persistent
            weighted += persistent * (i - 9) / 9
            count++
        }
        var target = count ? sum / count : 0
        var tau = target > tonalStrength ? 0.045 : 0.14
        tonalStrength += (target - tonalStrength) * (1 - Math.exp(-seconds / tau))
        if (sum > 0.01)
            tonalColor += (weighted / sum - tonalColor) * (1 - Math.exp(-seconds / 0.09))
        previousTonalBands = values.slice()
    }
    property real low: reactive ? average(0, 4) : 0
    property real middle: reactive ? average(4, 10) : 0
    property real upper: reactive ? average(10, 28) : 0
    property real level: reactive ? energy : 0
    readonly property real energy: average(0, 28)
    // Separate sub-bass attacks from sustained upper bass; these are bands, not stems.
    readonly property real bass: average(0, 4)

    function average(start, end) {
        var sum = 0
        end = Math.min(end, bands.length)
        for (var i = start; i < end; ++i) sum += bands[i]
        return end > start ? sum / (end - start) : 0
    }
    function clearSignal() { bands = []; frameTime = 0; punch = 0; tonalStrength = 0; tonalColor = 0.5; previousTonalBands = [] }
    function syncCapture() {
        if (reactive) backend.startSpectrum("quiet-room")
        else { backend.stopSpectrum("quiet-room"); clearSignal() }
    }
    onReactiveChanged: syncCapture()
    Component.onCompleted: syncCapture()
    Component.onDestruction: backend.stopSpectrum("quiet-room")
    onPresentationActiveChanged: if (presentationActive) {
        lastLyricElapsed = -1
        lyricMoment.reset()
        recomputeLyrics()
        Qt.callLater(room.forceActiveFocus)
    }
    Connections {
        target: backend
        function onSpectrumFrame(values) {
            if (!room.reactive) return
            room.bands = values.slice(0, 28).map(function(v) {
                return isFinite(Number(v)) ? Math.max(0, Math.min(1, Number(v))) : 0
            })
            var now = Date.now()
            room.updateTonal(room.bands, room.frameTime ? Math.min(0.05, Math.max(0.001, (now - room.frameTime) / 1000)) : 0.008)
            room.frameTime = now
        }
        function onSpectrumPulse(value) {
            if (room.reactive && isFinite(value))
                room.punch = Math.max(room.punch, Math.max(0, Math.min(1, value)))
        }
        function onStatusChanged() { if (room.presentationActive) room.recomputeLyrics() }
        function onLyricsChanged() { if (room.presentationActive) room.recomputeLyrics() }
        function onCurrentSongChanged() { room.clearSignal(); room.currentLyric = -1; room.lastLyricElapsed = -1; lyricMoment.reset() }
    }
    Timer {
        interval: 100
        repeat: true
        running: room.reactive
        onTriggered: if (Date.now() - room.frameTime > 400) room.clearSignal()
    }
    FrameAnimation {
        id: motionClock
        running: room.reactive && (room.level > 0.005 || room.punch > 0.001) && !room.resizeActive
        onTriggered: {
            room.punch *= Math.exp(-frameTime * 5.0)
        }
    }

    Rectangle { anchors.fill: parent; color: Theme.bg }
    ArchiveWash {
        anchors.fill: parent
        sourceFile: backend.currentSong.file || ""
        veil: 0.60
        fitStrength: 0
    }
    Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.68 }

    Image {
        id: edgeArtwork
        visible: false
        source: backend.currentSong.file ? "image://art/full:" + encodeURIComponent(backend.currentSong.file) : ""
        sourceSize: Qt.size(128, 128)
        asynchronous: true
        smooth: true
    }
    // Artwork colors feed the light; audio alone changes its shape.
    ShaderEffect {
        id: light
        objectName: "quietRoomHalo"
        anchors.fill: parent
        property vector2d itemSize: Qt.vector2d(width, height)
        property real radius: room.coverSize * 0.79
        property real coverExtent: room.coverSize
        property variant artwork: edgeArtwork
        property real artworkReady: edgeArtwork.status === Image.Ready ? 1 : 0
        property vector4d bandA: Qt.vector4d(room.average(4,6),room.average(6,8),room.average(8,10),room.average(10,12))
        property vector4d bandB: Qt.vector4d(room.average(12,14),room.average(14,16),room.average(16,18),room.average(18,20))
        property vector4d bandC: Qt.vector4d(room.average(20,22),room.average(22,24),room.average(24,26),room.average(26,28))
        property real punch: room.punch
        property vector4d audio: Qt.vector4d(room.low, room.middle, room.average(19, 28), room.level)
        property vector2d tonal: Qt.vector2d(room.tonalStrength, room.tonalColor)
        property color tint: Theme.primary
        fragmentShader: "shaders/quietroom.frag.qsb"
    }
    Item {
        id: cover
        objectName: "quietRoomCover"
        anchors.centerIn: parent
        width: room.coverSize
        height: width
        MediaArtwork {
            id: quietArtwork
            anchors.fill: parent
            kind: "album"
            decodeSize: 1536
            source: backend.currentSong.file ? "image://art/full:" + encodeURIComponent(backend.currentSong.file) : ""
        }
        Rectangle {
            x: quietArtwork.imageRect.x
            y: quietArtwork.imageRect.y
            width: quietArtwork.imageRect.width
            height: quietArtwork.imageRect.height
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(Theme.text, 0.15)
        }
        MouseArea {
            x: quietArtwork.imageRect.x
            y: quietArtwork.imageRect.y
            width: quietArtwork.imageRect.width
            height: quietArtwork.imageRect.height
            cursorShape: Qt.PointingHandCursor
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Return to Now Playing"
            Accessible.onPressAction: room.closed()
            onClicked: room.closed()
            Keys.onReturnPressed: room.closed()
            Keys.onSpacePressed: room.closed()
            Rectangle { anchors.fill: parent; anchors.margins: -5; color: "transparent"; border.width: 2; border.color: Theme.text; visible: parent.activeFocus }
        }
    }
    Column {
        id: songInfo
        objectName: "quietRoomSongInfo"
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(24, room.height * 0.055)
        width: Math.min(1000, room.width * 0.86)
        spacing: 8
        Text {
            objectName: "quietRoomSongTitle"
            width: parent.width
            text: backend.currentSong.title || "—"
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            color: "#f3f3f5"
            font.family: Theme.displayFont
            font.pixelSize: Math.max(24, Math.min(42, room.height * 0.040))
            font.weight: Font.Medium
        }
        Text {
            objectName: "quietRoomSongCredits"
            width: parent.width
            text: [backend.currentSong.artist || "", backend.currentSong.album || ""].filter(function(v) { return v.length > 0 }).join("  ·  ")
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            color: "#aeb2b7"
            font.family: Theme.font
            font.pixelSize: Math.max(14, Math.min(18, room.height * 0.018))
        }
    }
    LyricCrawl {
        id: lyricMoment
        objectName: "quietRoomLyrics"
        anchors.horizontalCenter: parent.horizontalCenter
        y: cover.y + cover.height + Math.max(12, Math.min(28, room.height * 0.025))
        width: Math.min(900, room.width * 0.88)
        activeSize: Math.max(20, Math.min(36, room.height * 0.036))
        previousSize: Math.max(14, Math.min(20, room.height * 0.022))
        animate: room.presentationActive && Theme.pageAnim && !room.resizeActive
        visible: room.presentationActive && room.currentLyric >= 0
    }
    Shortcut { sequence: "Esc"; enabled: room.presentationActive && !room.navigationOpen; onActivated: room.closed() }
}
