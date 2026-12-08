"""Adversarial async-plan checks against the production session/backend seam."""
import unittest
from types import SimpleNamespace

from tests import test_queue_session as session_fixtures
from ampere.mpdclient import Backend


class QueueSessionPlanRaceTests(unittest.TestCase):
    def backend(self):
        fixture = session_fixtures.QueueSessionTests()
        fixture.setUp()
        self.addCleanup(fixture.tearDown)
        self.addCleanup(fixture.doCleanups)
        b = fixture.backend([f'original-{i}' for i in range(100)])
        b._disliked = []
        b._library.songs = [
            dict(file=f'original-{i}', title=f'Original {i}', artist=f'Artist {i}', genre='Rock')
            for i in range(100)
        ] + [dict(file='pick-a', title='A', artist='New A', genre='Rock'),
             dict(file='pick-b', title='B', artist='New B', genre='Rock')]
        b._search_index = [{'song': song} for song in b._library.songs]
        b._song = dict(b._queue[0])
        return b

    def plan(self, b, mode):
        self.assertTrue(b.requestContextShuffle(mode, {'kind': 'queue'}))
        b.started[-1]()
        payload = b._contextShuffleReady.payloads[-1]
        self.assertFalse(payload['error'], payload['error'])
        return payload

    def test_hidden_only_append_invalidates_an_older_shuffle_plan(self):
        b = self.backend()
        # Initial publication includes current+49; fill the final upcoming slot.
        self.assertTrue(Backend._publish_queue_session(b, b._queue_session.clone(), append=True))
        payload = self.plan(b, 'standard')
        before = [dict(song) for song in b._queue]
        self.assertTrue(b._request_queue_intent('append', {
            'files': ('manual-addition',), 'manualQueueEdit': True}))
        # Buffer is full, so this edit changes the logical pool but not daemon rows.
        self.assertEqual(before, b._queue)
        self.assertFalse(b._on_context_shuffle_ready(payload))
        self.assertIn('manual-addition', b._queue_session.files(b._queue_session.source))

    def test_setting_refresh_preserves_originals_and_rejects_older_settings(self):
        b = self.backend()
        def pick(collection, songs, **kw):
            file = 'pick-b' if kw['options']['musicalSimilarity'] == 3 else 'pick-a'
            return [song for song in songs if song['file'] == file][:kw['limit']]
        b._smart_mix = SimpleNamespace(select_collection=pick)
        self.assertTrue(b._on_context_shuffle_ready(self.plan(b, 'smart')))
        self.assertIn('pick-a', [song['file'] for song in b._queue])
        current = dict(b._queue[0])
        original_source = b._queue_session.files(b._queue_session.source)
        options = dict(b.smartShuffleOptions)
        options['musicalSimilarity'] = 2
        self.assertTrue(b.setSmartShuffleOptions(options))
        old_work = b.started[-1]
        options['musicalSimilarity'] = 3
        self.assertTrue(b.setSmartShuffleOptions(options))
        newest_work = b.started[-1]
        old_work()
        self.assertFalse(b._on_context_shuffle_ready(b._contextShuffleReady.payloads[-1]))
        newest_work()
        payload = b._contextShuffleReady.payloads[-1]
        self.assertFalse(payload['error'], payload['error'])
        self.assertTrue(b._on_context_shuffle_ready(payload))
        self.assertEqual(current, b._queue[0])
        self.assertEqual(original_source, b._queue_session.files(b._queue_session.source))
        self.assertNotIn('pick-a', [song['file'] for song in b._queue])
        self.assertIn('pick-b', [song['file'] for song in b._queue])

    def test_completed_smart_repeat_selects_fresh_picks_and_keeps_full_source(self):
        b = self.backend()
        b._repeat = True
        b._queue_session.repeat = True
        calls = []
        def pick(collection, songs, **kw):
            calls.append(1)
            file = 'pick-a' if len(calls) == 1 else 'pick-b'
            return [song for song in songs if song['file'] == file][:kw['limit']]
        b._smart_mix = SimpleNamespace(select_collection=pick)
        self.assertTrue(b._on_context_shuffle_ready(self.plan(b, 'smart')))
        original_source = b._queue_session.files(b._queue_session.source)
        position = 0
        while position < len(b._queue):
            b._queue_pos = position
            b._song = dict(b._queue[position])
            Backend._maybe_queue_session_refill(b)
            position += 1
        self.assertFalse(b._queue_session.remaining())
        previous_position = len(b._queue) - 1
        b._state = 'stop'; b._song = {}; b._queue_pos = -1
        self.assertTrue(Backend._complete_queue_session(b, 'play', previous_position, b._queue[previous_position]['id']))
        b.started[-1]()
        payload = b._contextShuffleReady.payloads[-1]
        self.assertFalse(payload['error'], payload['error'])
        self.assertTrue(b._on_context_shuffle_ready(payload))
        self.assertEqual(2, len(calls))
        self.assertEqual(1, b._queue_session.pass_number)
        self.assertEqual(original_source, b._queue_session.files(b._queue_session.source))
        self.assertIn('pick-b', [song['file'] for song in b._queue])
        self.assertNotIn('pick-a', [song['file'] for song in b._queue])

    def test_play_next_edit_stays_next_when_leaving_smart_and_restoring_source(self):
        b = self.backend()
        b._library.songs.append(dict(file='manual-next', title='Manual', artist='Manual'))
        b._search_index = [{'song': song} for song in b._library.songs]
        self.assertTrue(b._on_context_shuffle_ready(self.plan(b, 'standard')))
        self.assertTrue(b._on_context_shuffle_ready(self.plan(b, 'smart')))
        self.assertTrue(b._request_queue_intent('insert-next', {
            'file': 'manual-next', 'afterCurrent': True, 'manualQueueEdit': True}))
        self.assertEqual('smart', b.contextShuffleMode)
        self.assertEqual('manual-next', b._queue[1]['file'])
        self.assertTrue(b.cycleContextShuffle({'kind': 'queue'}))
        self.assertEqual('standard', b.contextShuffleMode)
        self.assertEqual('manual-next', b._queue[1]['file'])
        self.assertTrue(b.cycleContextShuffle({'kind': 'queue'}))
        self.assertEqual('off', b.contextShuffleMode)
        self.assertEqual('manual-next', b._queue[1]['file'])

    def test_new_queue_snapshot_cannot_consume_using_old_playhead_index(self):
        from ampere.playback import QueueSnapshotStore, QueueSnapshotResult
        from ampere.queue_session import QueueSession
        b = self.backend()
        b._queue = [dict(id=i+1, file=f'old-{i}') for i in range(100)]
        b._queue_pos = 70
        b._song = dict(b._queue[70])
        b._cur_songid = '71'
        staged = QueueSession([f'new-{i}' for i in range(100)])
        staged.materialized = staged.source[:50]
        b._queue_session_pending = staged
        b._queue_resume_dirty = True
        b._queue_refresh_generation = 1
        b._queue_refresh_pending = False
        b._queue_refresh_busy = True
        b._queue_refresh_failed = False
        b._queue_snapshots = QueueSnapshotStore(normalize=dict)
        b._dj_sweep_stale = lambda _status: None
        b.requestStatusRefresh = lambda: None
        rows = tuple(dict(id=i+1001, pos=i, file=f'new-{i}') for i in range(50))
        Backend._on_queue_refresh_ready(b, {
            'generation': 1, 'result': QueueSnapshotResult(True, rows),
            'playheadStatus': {'songid':'1001', 'song':'0', 'state':'play'},
        })
        self.assertIsNotNone(b._queue_session)
        self.assertGreaterEqual(len(b._queue_session.remaining()), 99)
        self.assertIn('new-1', b._queue_session.files(b._queue_session.remaining()))
