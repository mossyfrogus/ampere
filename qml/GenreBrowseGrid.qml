pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "."

// Approved Genres overview: equal landscape cards and direct alphabet access.
Item {
    id: wall
    property var genres: []
    property bool compact: false
    property string selectedLetter: ""
    property alias contentY: grid.contentY
    readonly property real originY: grid.originY
    signal openGenre(string name)
    readonly property var availableLetters: {
        var result = ({})
        for (var genre of genres) result[Theme.browseAlphaBucket(genre.name)] = true
        return result
    }
    function jump(letter) {
        if (!availableLetters[letter]) return
        selectedLetter = letter
        for (var i = 0; i < genres.length; i++) {
            if (Theme.browseAlphaBucket(genres[i].name) === letter) {
                grid.currentIndex = i
                grid.positionViewAtIndex(i, GridView.Beginning)
                return
            }
        }
    }
    onGenresChanged: { selectedLetter = ""; grid.positionViewAtBeginning() }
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
        objectName: "genreBrowseCards"
        anchors.top: letters.bottom
        anchors.topMargin: wall.compact ? 12 : 22
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        clip: true
        model: wall.genres
        readonly property int cols: Math.max(1, Math.min(5, Math.floor(width / (wall.compact ? 260 : 360))))
        cellWidth: width / cols
        cellHeight: Math.min(240, (cellWidth - 20) * 0.56) + 24
        reuseItems: true
        cacheBuffer: cellHeight * 2
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ArchiveScrollBar {}
        delegate: Item {
            required property var modelData
            required property int index
            width: grid.cellWidth
            height: grid.cellHeight
            GenreMosaicCard {
                objectName: "genreBrowseCard_" + parent.index
                width: parent.width - 20
                height: parent.height - 24
                genre: parent.modelData
                compact: wall.compact
                onOpenRequested: name => wall.openGenre(name)
            }
        }
    }
}
