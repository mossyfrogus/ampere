import unittest
from ampere.search_recents import clean_recent_searches

class RecentSearchTests(unittest.TestCase):
    def test_query_text_and_invalid_entities_are_not_history(self):
        self.assertEqual(clean_recent_searches(['typo', {'kind':'album'}, {'kind':'song','title':'missing file'}]), [])
    def test_identity_deduplication_keeps_newest_metadata(self):
        rows = [{'kind':'song','file':'a.flac','title':'New'}, {'kind':'song','file':'a.flac','title':'Old'}, {'kind':'artist','name':'Aurora'}, {'kind':'artist','name':'AURORA'}]
        result=clean_recent_searches(rows)
        self.assertEqual(len(result),2)
        self.assertEqual(result[0]['title'],'New')
    def test_history_is_bounded(self):
        self.assertEqual(len(clean_recent_searches([{'kind':'song','file':str(i)} for i in range(30)])),20)
    def test_song_is_recorded_only_after_successful_playback(self):
        from ampere.mpdclient import Backend
        class Harness:
            def __init__(self):
                self.saved=[]
            def _play_explicit(self, files, index, **kwargs):
                self.callback=kwargs['on_finished']
                return True
            def rememberSearchMedia(self, item):
                self.saved.append(item)
        h=Harness()
        self.assertTrue(Backend.playSearchSong(h, {'file':'a.flac','title':'A'}))
        self.assertEqual(h.saved,[])
        h.callback(False)
        self.assertEqual(h.saved,[])
        h.callback(True)
        self.assertEqual(h.saved[0]['file'],'a.flac')
