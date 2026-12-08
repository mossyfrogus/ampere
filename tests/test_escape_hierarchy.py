"""Execute the real router functions with isolated page owners (no MPD)."""
import re
import unittest
from pathlib import Path
from PySide6.QtCore import QCoreApplication
from PySide6.QtQml import QJSEngine

APP = QCoreApplication.instance() or QCoreApplication([])
SOURCE = (Path(__file__).parents[1] / 'qml/Main.qml').read_text()

class EscapeHierarchyTests(unittest.TestCase):
    def setUp(self):
        self.js = QJSEngine()
        self.run_js('''
var mode='now', searchOpen=false, browsePath='', artistName='', artistPath='', albumPath='', albumName='', nowBare=false;
var albumParent={kind:'library',tab:'albums'},artistParent={kind:'library',tab:'artists'};
var backStack=['unrelated-page'];
var trackEditor={visible:false,close:function(){this.visible=false}};
var topSearch={close:function(){}};
var archiveHeader={menuOpen:false,pinned:false,openMenu:function(){this.menuOpen=true},closeMenu:function(){this.menuOpen=false}};
var queuePane={visible:false,wanted:false};
var nowPresentation={item:{panelsOpen:false,closePanels:function(){this.panelsOpen=false}}};
var homePage={discoverLaneKey:'',closeDiscover:function(){this.discoverLaneKey=''}};
var appHeader={query:'',releaseField:function(){}};
var libraryPage={tab:'albums',selectedPlaylist:'',selectedGenre:'',
 openRoom:function(t){this.tab=t;this.selectedGenre='';this.selectedPlaylist=''},
 openPlaylist:function(n){this.tab='playlists';this.selectedPlaylist=n},
 openGenre:function(n){this.tab='genres';this.selectedGenre=n},
 showAllGenres:function(){this.selectedGenre=''}};
function dismissNavigation(){archiveHeader.closeMenu()}
function openSearchFor(q){searchOpen=true;appHeader.query=q}
''')
        for name in ['detailParent','showParent','openArtist','openAlbum','closeSearch','exitSearchToNow','navigate','openLibrarySection','retreat']:
            match = re.search(r'    function '+name+r'\([^\n]*\).*?\n    }', SOURCE, re.S)
            self.assertIsNotNone(match, name)
            self.run_js(match.group())
    def run_js(self, code):
        result = self.js.evaluate(code)
        self.assertFalse(result.isError(), result.toString())
        return result
    def test_album_collection_then_now_then_menu_ignores_history(self):
        self.run_js("mode='browse';openAlbum('Artist/Album','Album');retreat()")
        self.assertEqual(self.run_js('mode').toString(),'browse')
        self.assertEqual(self.run_js('libraryPage.tab').toString(),'albums')
        self.run_js('retreat()');self.assertEqual(self.run_js('mode').toString(),'now')
        self.assertFalse(self.run_js('archiveHeader.menuOpen').toBool())
        self.run_js('retreat()');self.assertTrue(self.run_js('archiveHeader.menuOpen').toBool())
        self.assertFalse(self.run_js('archiveHeader.pinned').toBool())
    def test_artist_album_climbs_artist_and_artist_collection(self):
        self.run_js("mode='browse';libraryPage.tab='artists';openArtist('Artist','Artist');openAlbum('Artist/Album','Album');retreat()")
        self.assertEqual(self.run_js('mode').toString(),'artist')
        self.run_js('retreat()');self.assertEqual(self.run_js('libraryPage.tab').toString(),'artists')
    def test_genre_and_playlist_detail(self):
        for tab, field in [('genres','selectedGenre'),('playlists','selectedPlaylist')]:
            self.run_js(f"mode='browse';browsePath='';libraryPage.tab='{tab}';libraryPage.{field}='Chosen';openAlbum('A/B','B');retreat()")
            self.assertEqual(self.run_js('libraryPage.'+field).toString(),'Chosen')
            self.run_js('retreat()');self.assertEqual(self.run_js('libraryPage.'+field).toString(),'')
    def test_folders_climb_one_directory(self):
        self.run_js("mode='browse';browsePath='A/B/C';retreat()")
        self.assertEqual(self.run_js('browsePath').toString(),'A/B')
    def test_root_folder_and_deep_link_have_canonical_parents(self):
        self.run_js("mode='browse';libraryPage.tab='albums';browsePath='A';retreat()")
        self.assertEqual(self.run_js('libraryPage.tab').toString(),'folders')
        self.run_js("mode='artist';artistName='Unrelated';openAlbum('B/C','C',{kind:'library',tab:'albums'});retreat()")
        self.assertEqual(self.run_js('mode').toString(),'browse')
        self.assertEqual(self.run_js('libraryPage.tab').toString(),'albums')
    def test_search_detail_returns_to_search_then_now(self):
        self.run_js("searchOpen=true;appHeader.query='aurora';openAlbum('A/B','B');searchOpen=false;retreat()")
        self.assertTrue(self.run_js('searchOpen').toBool())
        self.assertEqual(self.run_js('appHeader.query').toString(),'aurora')
        self.run_js('retreat()');self.assertEqual(self.run_js('mode').toString(),'now')
    def test_editor_and_menu_dismiss_without_navigation(self):
        self.run_js("mode='settings';trackEditor.visible=true;retreat()")
        self.assertEqual(self.run_js('mode').toString(),'settings')
        self.run_js('archiveHeader.menuOpen=true;retreat()')
        self.assertEqual(self.run_js('mode').toString(),'settings')
        self.run_js('retreat()');self.assertEqual(self.run_js('mode').toString(),'now')

if __name__ == '__main__': unittest.main()
