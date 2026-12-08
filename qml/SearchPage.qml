pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "."

// Selected E1: design/proposals/search-page-refinements-2026-11-17/index.html?design=e1.
// SearchDropdown retains ownership of async requests and established media actions.
Item {
    id: page
    property string query: ""
    property var provider: backend
    readonly property var recentItems: provider && provider.recentSearches !== undefined ? provider.recentSearches : []
    signal closeRequested()
    signal escapeRequested()
    signal focusFieldRequested()
    signal openFolder(string path)
    signal openAlbum(string path, string album)
    signal openArtistPage(string name, string path)
    signal pageTapped()
    signal songPlayed()
    signal editTrack(var track)
    function open() { engine.open(); Qt.callLater(requestRecentPortraits) }
    function close() { engine.close() }
    function clearResults() { engine.clearResults() }
    function scheduleRefresh() { engine.scheduleRefresh() }
    function revealResults() {
        scroll.cancelFlick()
        scroll.contentY = 0
    }
    onQueryChanged: revealResults()
    function expandAll() { revealResults(); engine.expandAll() }
    function focusFirst() {
        var row = artists.count ? artists.itemAt(0) : songs.count ? songs.itemAt(0) : recents.count ? recents.itemAt(0) : null
        if (row) row.forceActiveFocus(); else focusFieldRequested()
    }
    function openFirstRowMenu() { if (songs.count) songs.itemAt(0).openMenu() }
    function activate(kind, data) {
        if (kind === "artist") engine.activateArtist(data)
        else if (kind === "album") engine.activateAlbum(data)
        else engine.activateSong(data)
    }
    function reveal(item) {
        var y = item.mapToItem(content, 0, 0).y
        if (y < scroll.contentY) scroll.contentY = y
        else if (y + item.height > scroll.contentY + scroll.height)
            scroll.contentY = Math.min(scroll.contentHeight - scroll.height, y + item.height - scroll.height + 16)
    }
    Component.onCompleted: Qt.callLater(requestRecentPortraits)
    onRecentItemsChanged: Qt.callLater(requestRecentPortraits)
    onVisibleChanged: if (visible) Qt.callLater(requestRecentPortraits)
    function requestRecentPortraits() {
        for (var item of recentItems) if (item.kind === "artist") engine.ensurePortrait(item.name, true)
    }
    SearchDropdown {
        id: engine
        objectName: "searchEngine"
        width: page.width; height: page.height
        presentationEnabled: false
        searchProvider: page.provider
        readinessProvider: page.provider
        actionProvider: page.provider
        bioProvider: page.provider
        query: page.query
        songPreviewLimit: 4
        onSongPlayed: page.songPlayed()
        onCloseRequested: page.closeRequested()
        onFocusFieldRequested: page.focusFieldRequested()
        onOpenFolder: path => page.openFolder(path)
        onOpenAlbum: (path, album) => page.openAlbum(path, album)
        onOpenArtistPage: (name, path) => page.openArtistPage(name, path)
        onEditTrack: track => page.editTrack(track)
    }
    component Label: Text {
        color: Theme.washInk
        font.family: Theme.font
        font.pixelSize: 18
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component GroupLabel: Label {
        font.pixelSize: 11
        font.letterSpacing: 1.8
        color: Theme.washMuted
        topPadding: 16; bottomPadding: 8
    }
    component Result: Item {
        id: row
        required property var modelData
        property string kind: "song"
        property bool tile: false
        readonly property string title: kind === "artist" ? modelData.name || "Unknown artist" : kind === "album" ? modelData.album || "Untitled album" : modelData.title || "Untitled"
        readonly property string subtitle: kind === "artist" ? "Artist" : (modelData.artist || "") + (tile ? " · Song" : "")
        readonly property int artSize: tile ? Math.min(150, width) : 48
        function activate() { page.activate(kind, modelData) }
        function openMenu() { if (kind === "song") menu.openAt(row, 24, height) }
        height: tile ? artSize + 64 : 64
        activeFocusOnTab: visible
        Accessible.role: Accessible.Button
        Accessible.name: (kind === "song" ? "Play " : "Open ") + title
        Accessible.onPressAction: activate()
        Keys.onReturnPressed: activate()
        Keys.onSpacePressed: activate()
        Keys.onEscapePressed: page.escapeRequested()
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && event.modifiers & Qt.ShiftModifier)) { openMenu(); event.accepted = true }
        }
        onActiveFocusChanged: if (activeFocus) page.reveal(row)
        Rectangle {
            anchors.fill: parent
            color: hover.hovered && !row.tile ? Qt.alpha(Theme.primary, .045) : "transparent"
            border.width: row.activeFocus ? 1 : 0
            border.color: Theme.focusRing
        }
        MediaArtwork {
            id: art
            y: row.tile ? 0 : 8
            width: row.artSize; height: width
            kind: row.kind
            source: row.kind === "artist" ? engine.artistArtwork(row.modelData.name, row.modelData.cover)
                : engine.artKey(row.kind === "album" ? row.modelData.cover : row.modelData.file)
        }
        Column {
            x: row.tile ? 0 : 64
            y: row.tile ? art.height + 10 : 12
            width: row.tile ? row.width : Math.max(0, row.width - 110)
            spacing: 4
            Label { width: parent.width; text: row.title; font.pixelSize: row.tile ? 14 : 16; color: hover.hovered ? Theme.primary : Theme.washInk }
            Label { width: parent.width; text: row.subtitle; font.pixelSize: 12; color: Theme.washMuted }
        }
        Label {
            visible: !row.tile && row.kind === "song"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            text: Theme.fmtTime(Number(row.modelData.duration || 0))
            font.pixelSize: 11; color: Theme.washMuted
        }
        TrackActionMenu { id: menu; trackData: row.modelData; onPlayNow: row.activate(); onEditRequested: track => page.editTrack(track) }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { acceptedButtons: Qt.LeftButton; onTapped: row.activate() }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: row.openMenu() }
    }
    Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.height + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Observe taps where the Flickable receives them without stealing
        // result activation or treating a scroll gesture as dismissal.
        TapHandler {
            parent: scroll
            gesturePolicy: TapHandler.DragThreshold
            onTapped: page.pageTapped()
        }
        ScrollBar.vertical: ScrollBar {}
        Item {
            id: content
            x: Math.max(24, scroll.width * .055)
            width: scroll.width - 2 * x
            height: 80 + Math.max(suggestions.height, recentColumn.y - 80 + recentColumn.height)
            readonly property bool stacked: width < 540
            Label { text: "Search"; font.pixelSize: 44; font.weight: Font.Light; height: 64 }
            Column {
                id: suggestions
                objectName: "searchSuggestions"
                y: 80
                width: content.stacked ? content.width : (content.width - 48) * .68
                spacing: 0
                Label { text: "Suggestions"; bottomPadding: 12 }
                Label {
                    width: parent.width
                    visible: page.query.trim().length < 2 || engine.searchPending || engine.failure !== "" || engine.empty || !engine.libraryReady
                    text: !engine.libraryReady ? "Your library is loading…"
                        : page.query.trim().length === 0 ? "Start typing to find songs and artists."
                        : page.query.trim().length === 1 ? "Keep typing to find your music."
                        : engine.failure ? "Search couldn’t finish. Try again."
                        : engine.searchPending ? "Searching…" : "No matching music."
                    color: Theme.washMuted; font.pixelSize: 14
                    wrapMode: Text.Wrap; elide: Text.ElideNone
                    topPadding: 16; bottomPadding: 16
                }
                SettingsTextButton { visible: engine.failure !== ""; text: "Try again"; onClicked: engine.retry() }
                Column {
                    width: parent.width
                    visible: page.query.trim().length >= 2 && !engine.hintOnly
                    opacity: engine.stale ? .45 : 1
                    GroupLabel { text: "ARTISTS"; visible: engine.allArtists.length > 0 }
                    Repeater { id: artists; model: engine.expanded ? engine.allArtists : engine.allArtists.slice(0, 2); delegate: Result { width: suggestions.width; kind: "artist" } }
                    GroupLabel { text: engine.closestOnly ? "CLOSEST SONGS" : "SONGS"; visible: engine.displayedSongs.length > 0 }
                    Repeater { id: songs; model: engine.displayedSongs; delegate: Result { width: suggestions.width } }
                    GroupLabel { text: "ALBUMS"; visible: engine.allAlbums.length > 0 }
                    Repeater { model: engine.expanded ? engine.allAlbums : engine.allAlbums.slice(0, 2); delegate: Result { width: suggestions.width; kind: "album" } }
                    GroupLabel { text: "LYRICS"; visible: engine.lyricHits.length > 0 }
                    Repeater { model: engine.expanded ? engine.lyricHits : engine.lyricHits.slice(0, 2); delegate: Result { width: suggestions.width } }
                    SettingsTextButton { visible: !engine.expanded && (engine.allDisplayedSongs.length > engine.songPreviewLimit || engine.allArtists.length > 2 || engine.allAlbums.length > 2 || engine.lyricHits.length > 2); text: "Show all results"; onClicked: engine.expandAll() }
                }
            }
            Rectangle {
                visible: !content.stacked
                x: recentColumn.x - 24; y: 80
                width: 1; height: recentColumn.height
                color: Qt.alpha(Theme.washInk, .07)
            }
            Column {
                id: recentColumn
                objectName: "recentSearchCollection"
                x: content.stacked ? 0 : suggestions.width + 48
                y: content.stacked ? suggestions.y + suggestions.height + 40 : 80
                width: content.stacked ? content.width : content.width - x
                spacing: 12
                Label { text: "Recent searches"; width: parent.width; bottomPadding: 12 }
                Label {
                    visible: page.recentItems.length === 0
                    width: parent.width; font.pixelSize: 14; color: Theme.washMuted
                    text: "Songs you play and artists you open from search will appear here."
                    wrapMode: Text.Wrap; elide: Text.ElideNone
                }
                Grid {
                    width: parent.width
                    columns: 2; columnSpacing: 24; rowSpacing: 20
                    Repeater {
                        id: recents
                        model: page.recentItems
                        delegate: Result {
                            objectName: "recentSearchItem"
                            width: Math.max(1, (recentColumn.width - 24) / 2)
                            kind: modelData.kind
                            tile: true
                        }
                    }
                }
            }
        }
    }
}
