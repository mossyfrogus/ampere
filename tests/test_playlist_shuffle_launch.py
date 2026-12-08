import unittest
from types import SimpleNamespace
from ampere.mpdclient import Backend

class PlaylistShuffleLaunchTests(unittest.TestCase):
    def test_confirmed_launch_sets_standard_before_opening_queue(self):
        calls = []
        backend = SimpleNamespace(
            _set_context_shuffle_mode=lambda mode: calls.append(mode),
            _finish_playlist_launch=lambda name, ok: calls.append((name, ok)),
            playlistShuffleStarted=SimpleNamespace(emit=lambda: calls.append('queue')))
        self.assertFalse(Backend._finish_playlist_shuffle(backend, 'Mix', False))
        self.assertEqual([], calls)
        self.assertTrue(Backend._finish_playlist_shuffle(backend, 'Mix', True))
        self.assertEqual(['standard', ('Mix', True), 'queue'], calls)

    def test_shuffle_keeps_source_order_and_does_not_reapply_old_mode(self):
        captured = []
        backend = SimpleNamespace(
            _drop_disliked=lambda files: files,
            _shuffle_order=lambda files: list(reversed(files)),
            _explicit_queue_request=lambda files, *a, **k: {'files':tuple(files)},
            _request_soft_queue_intent=lambda kind, request, **kw: captured.append((kind, request)) or True)
        self.assertTrue(Backend._apply_playlist_action(backend, 'shuffle-now', 'Mix', ['a','b']))
        self.assertEqual(('b','a'), captured[0][1]['files'])
        self.assertEqual(('a','b'), captured[0][1]['authoredFiles'])
        self.assertEqual('playlist', captured[0][1]['queueContext'])
