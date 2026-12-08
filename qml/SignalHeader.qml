import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

// One Ampere search instrument. The persistent shell owns the wordmark;
// Search owns only this line field, the recent-searches plane beneath it
// (artboard `B · Search bar history`, DECISIONS 2026-08-20 #5/#6), and the
// full-room Record Wall below.
Item {
    id: header

    property Item fieldHost: null
    signal dismissDrawer()
    signal activated()
    signal backRequested()
    property real maximumHistoryHeight: -1
    function containsInputPoint(source, x, y) {
        function contains(item) {
            var p = item.mapFromItem(source, x, y)
            return item.visible && p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height
        }
        if (contains(field)) return true
        return false
    }
    function releaseField() { search.focus = false }
    property alias query: search.text
    property var historyProvider: backend
    readonly property var history: historyProvider
        && historyProvider.searchHistory !== undefined
        ? historyProvider.searchHistory : []
    readonly property bool historyOpen: false
    readonly property bool wideSearch: width >= 1000
    readonly property real historyHeight: maximumHistoryHeight >= 0 ? maximumHistoryHeight : (wideSearch ? Math.max(140, height - 210) : 150)
    // Main's global Esc defers to the staged-Esc contract through these.
    readonly property bool fieldHasFocus: search.activeFocus
    function restoreResults() { if (query.trim() !== "") { results.open(); results.scheduleRefresh(); } }
    function focusField() { search.forceActiveFocus(); }
    property int historyIndex: -1

    signal openFolder(string path)
    signal openAlbum(string path, string album)
    signal openArtist(string name, string path)
    signal songPlayed()
    signal editTrack(var track)
    signal dismiss()

    function focusSearch() {
        search.forceActiveFocus();
        Qt.callLater(search.selectAll);
    }
    // Clear is an explicit choice (S-09/S-14): empties text + results and
    // hands focus back to the field.
    function clearSearch() {
        search.text = "";
        results.clearResults();
        results.open();
        search.forceActiveFocus();
    }
    // Closing keeps the last query and results (Iann verdict #5); reopening
    // restores them through focusSearch().
    function closeSearch() {
        dismiss();
    }
    function escapeField() { backRequested(); }
    function submit() {
        var trimmed = search.text.trim();
        if (historyOpen && historyIndex >= 0 && historyIndex < history.length) {
            runHistory(history[historyIndex]);
            return;
        }
        if (trimmed.length >= 2)
            results.expandAll();
    }
    function remember(text) {
        if (historyProvider && typeof historyProvider.rememberSearch === "function")
            historyProvider.rememberSearch(text);
    }
    function runHistory(text) {
        historyIndex = -1;
        search.text = text;
        // History is an explicit search even when its text is unchanged.
        results.scheduleRefresh();
        if (search.text.trim() !== "") results.open();
        search.forceActiveFocus();
        Qt.callLater(function() {
            search.cursorPosition = search.text.length;
            header.dismissDrawer();
        });
    }
    function forget(text) {
        if (historyProvider && typeof historyProvider.forgetSearch === "function")
            historyProvider.forgetSearch(text);
        historyIndex = Math.min(historyIndex, history.length - 1);
    }
    function clearHistory() {
        if (historyProvider && typeof historyProvider.clearSearchHistory === "function")
            historyProvider.clearSearchHistory();
        historyIndex = -1;
        search.forceActiveFocus();
    }
    // Verification seam: open the shared track menu on the first song row
    // without synthetic pointer input.
    function openFirstRowMenu() { results.openFirstRowMenu(); }
    function moveHistory(step) {
        if (!history.length)
            return;
        historyIndex = (historyIndex + step + history.length) % history.length;
    }

    MouseArea {
        anchors.fill: parent
        z: 0
        onClicked: header.dismissDrawer()
    }

    SearchPage {
        id: results
        z: 1
        anchors.fill: parent
        anchors.leftMargin: 0
        anchors.topMargin: 88
        query: search.text
        onPageTapped: header.dismissDrawer()
        onSongPlayed: header.songPlayed()
        onCloseRequested: header.closeSearch()
        onEscapeRequested: header.backRequested()
        onFocusFieldRequested: search.forceActiveFocus()
        onEditTrack: track => header.editTrack(track)
        onOpenFolder: p => {
            header.openFolder(p);
            header.closeSearch();
        }
        onOpenAlbum: (p, a) => {
            header.openAlbum(p, a);
            header.closeSearch();
        }
        onOpenArtistPage: (n, p) => {
            header.openArtist(n, p);
            header.closeSearch();
        }
    }

    Rectangle {
        id: field
        parent: header.fieldHost || header
        z: 2
        anchors.top: parent.top
        anchors.topMargin: header.fieldHost ? 0 : 20
        anchors.horizontalCenter: parent.horizontalCenter
        width: header.fieldHost ? header.fieldHost.width : Math.min(500, Math.max(280, header.width * 0.42))
        height: 44
        color: "transparent"

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: search.activeFocus ? 2 : 1
            color: search.activeFocus ? Theme.primary : Theme.washHair
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 10
            Icon {
                name: "search"
                size: 15
                color: search.activeFocus ? Theme.primary : Theme.washMuted
            }
            TextField {
                id: search
                onActiveFocusChanged: if (activeFocus) {
                    header.activated()
                    // Result activation closes the room but retains the query.
                    results.open()
                }
                Layout.fillWidth: true
                background: null
                color: Theme.washInk
                selectionColor: Qt.alpha(Theme.primary, 0.28)
                selectedTextColor: Theme.washInk
                placeholderText: "Search your archive"
                Accessible.name: "Search your archive"
                placeholderTextColor: Theme.washFaint
                font.family: Theme.font
                font.pixelSize: Theme.fsBody
                selectByMouse: true
                onTextChanged: header.historyIndex = -1
                Keys.onReturnPressed: header.submit()
                Keys.onEnterPressed: header.submit()
                // Staged Esc (S-09): from a result, Esc returns here (owned
                // by the room); from the field, Esc closes the room and the
                // query survives for the next opening.
                Keys.onEscapePressed: header.escapeField()
                Keys.onDownPressed: {
                    if (header.historyOpen && search.text === "")
                        header.moveHistory(1);
                    else
                        results.focusFirst();
                }
                Keys.onUpPressed: if (header.historyOpen) header.moveHistory(-1)
            }
            GlowButton {
                visible: search.text !== ""
                activeFocusOnTab: false
                icon: "close"
                tip: "Clear search"
                onClicked: header.clearSearch()
            }
        }
    }

}
