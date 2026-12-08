pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "."

Item {
    id: wall
    property string kind: "album"
    property var albums: []
    property var artists: []
    property var songs: []
    property var fileList: []
    property bool compact: false
    property string selectedLetter: ""
    property var portraitFor: function(name) { return "" }
    property var alphaValue: function(row) { return row.album || row.name || row.title || "" }
    readonly property var entries: kind === "album" ? albums : kind === "artist" ? artists : songs
    property int currentIndex: -1
    property alias contentY: grid.contentY
    readonly property real originY: grid.originY
    signal openAlbum(string path, string album)
    signal openArtist(string name, string path)
    signal portraitPriority(var visibleNames, var nearbyNames)
    readonly property var availableLetters: {
        var result = ({})
        for (var row of entries) result[Theme.browseAlphaBucket(alphaValue(row))] = true
        return result
    }
    function jumpToGlobalIndex(index) {
        currentIndex = index
        grid.positionViewAtIndex(index, GridView.Beginning)
        reportPortraitPriority()
    }
    function jump(letter) {
        if (!availableLetters[letter]) return
        selectedLetter = letter
        for (var i = 0; i < entries.length; i++)
            if (Theme.browseAlphaBucket(alphaValue(entries[i])) === letter) { jumpToGlobalIndex(i); return }
    }
    function reportPortraitPriority() {
        if (kind !== "artist" || !visible) return
        var first = Math.max(0, Math.floor(grid.contentY / grid.cellHeight) * grid.cols)
        var count = (Math.ceil(grid.height / grid.cellHeight) + 1) * grid.cols
        portraitPriority(entries.slice(first, first + count).map(x => x.name), entries.slice(first + count, first + count * 2).map(x => x.name))
    }
    onEntriesChanged: { selectedLetter = ""; grid.positionViewAtBeginning(); Qt.callLater(reportPortraitPriority) }
    onVisibleChanged: if (visible) Qt.callLater(reportPortraitPriority)
    Flow {
        id: letters
        width: parent.width
        spacing: 3
        Repeater {
            model: ["#"].concat("ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("")).concat(["Other"])
            delegate: Item {
                id: letter
                required property string modelData
                width: modelData === "Other" ? 58 : 29; height: 32
                enabled: !!wall.availableLetters[modelData]
                activeFocusOnTab: enabled
                Accessible.role: Accessible.Button
                Accessible.name: "Jump to " + modelData
                Accessible.onPressAction: wall.jump(modelData)
                Keys.onReturnPressed: wall.jump(modelData)
                Keys.onSpacePressed: wall.jump(modelData)
                Text { anchors.centerIn: parent; text: letter.modelData; font.family: Theme.font; font.pixelSize: 12; color: wall.selectedLetter === letter.modelData || hover.hovered || letter.activeFocus ? Theme.primary : Theme.washMuted; opacity: letter.enabled ? 1 : .25 }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: wall.jump(letter.modelData) }
            }
        }
    }
    GridView {
        id: grid
        anchors.top: letters.bottom; anchors.topMargin: wall.compact ? 10 : 22
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        clip: true
        model: wall.entries
        readonly property int cols: wall.kind === "song" ? 1 : Math.max(1, Math.floor(width / (wall.compact ? 170 : 224)))
        cellWidth: width / cols
        cellHeight: wall.kind === "song" ? 66 : Math.min(wall.compact ? 160 : 220, cellWidth - 24) + 92
        cacheBuffer: cellHeight * 2
        reuseItems: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ArchiveScrollBar {}
        onContentYChanged: priorityDelay.restart()
        Timer { id: priorityDelay; interval: 80; onTriggered: wall.reportPortraitPriority() }
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            readonly property real artSize: wall.kind === "song" ? 44 : Math.min(wall.compact ? 160 : 220, width - 24)
            MediaArtwork {
                id: art
                y: wall.kind === "song" ? 11 : 0
                width: cell.artSize; height: width
                kind: wall.kind
                source: wall.kind === "artist" ? String(wall.portraitFor(cell.modelData.name || "")).replace("portrait-full:", "portrait:") : "image://art/" + encodeURIComponent(cell.modelData.cover || cell.modelData.file || "")
            }
            Loader {
                active: wall.kind === "song"
                x: 58; width: parent.width - 58; height: 66
                sourceComponent: TrackRow {
                    trackData: cell.modelData; fileList: wall.fileList; rowIndex: cell.index
                    playOnSingleClick: true
                    subText: cell.modelData.artist || ""
                }
            }
            Item {
                id: tile
                visible: wall.kind !== "song"
                width: cell.artSize; height: parent.height - 20
                activeFocusOnTab: visible
                function activate() { if (wall.kind === "artist") wall.openArtist(cell.modelData.name || "", cell.modelData.path || ""); else wall.openAlbum(cell.modelData.path || "", cell.modelData.album || "") }
                Accessible.role: Accessible.Button
                Accessible.name: cell.modelData.name || cell.modelData.album || ""
                Accessible.onPressAction: activate()
                Keys.onReturnPressed: activate()
                Keys.onSpacePressed: activate()
                Column {
                    y: cell.artSize + 10; width: parent.width; spacing: 5
                    Text { width: parent.width; text: cell.modelData.name || cell.modelData.album || ""; font.family: Theme.font; font.pixelSize: 15; color: hover.hovered || tile.activeFocus ? Theme.primary : Theme.washInk; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Text { width: parent.width; text: wall.kind === "artist" ? Number(cell.modelData.albums || 0) + " albums" : cell.modelData.artist || ""; font.family: Theme.font; font.pixelSize: 12; color: Theme.washMuted; elide: Text.ElideRight }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: tile.activate() }
            }
        }
    }
}
