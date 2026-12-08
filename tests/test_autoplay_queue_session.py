import unittest
from types import SimpleNamespace
from unittest.mock import patch

from ampere.mpdclient import Backend
from ampere.queue_session import QueueSession


class AutoplayQueueSessionTests(unittest.TestCase):
    def backend(self, hidden=False):
        session = QueueSession(['current', 'next', 'hidden'] if hidden else ['current', 'next'])
        queue = [dict(file='current', id=1), dict(file='next', id=2)]
        session.materialized = session.source[:2]
        session.bind(queue)
        session.observe(0)
        jobs = []
        b = SimpleNamespace(_queue_session=session, _queue=queue, _queue_pos=0,
                            _song=queue[0], _state='play', _autoplay_on=True,
                            _radio_busy=False, _radio_retry_at=0, _repeat=False,
                            _context_shuffle_mode='off')
        b._start_worker = lambda work, **kw: jobs.append(work) or True
        return b, jobs

    def test_ordinary_session_admits_continuation_at_true_selection_tail(self):
        b, jobs = self.backend()
        with patch.object(Backend, '_context_shuffle_freshness', return_value=()):
            Backend._maybe_radio_refill(b)
        self.assertEqual(len(jobs), 1)
        self.assertTrue(b._radio_busy)

    def test_hidden_selection_blocks_continuation_before_refill(self):
        b, jobs = self.backend(hidden=True)
        Backend._maybe_radio_refill(b)
        self.assertEqual(jobs, [])

    def test_explicit_owners_off_pause_and_unverified_playhead_block(self):
        for change in ({'_repeat': True}, {'_dj_on': True},
                       {'_context_shuffle_mode': 'smart'}, {'_autoplay_on': False},
                       {'_state': 'pause'}, {'_song': {'id': 999}},
                       {'_queue_session_pending': object()}):
            with self.subTest(change=change):
                b, jobs = self.backend()
                for key, value in change.items():
                    setattr(b, key, value)
                Backend._maybe_radio_refill(b)
                self.assertEqual(jobs, [])

    def test_continuation_append_keeps_saved_orders_and_filtered_source(self):
        from tests.test_queue_session import QueueSessionTests
        fixture = QueueSessionTests()
        fixture.setUp()
        self.addCleanup(fixture.doCleanups)
        b = fixture.backend(['current', 'next'])
        session = b._queue_session
        filtered = session.add('filtered-original')
        session.source.append(filtered)
        session.orders['standard'] = list(session.materialized)
        session.mode = b._context_shuffle_mode = 'standard'
        b._autoplay_on = True
        b._autoplay_generation = 1
        b._radio_busy = True
        b._finish_radio_append = lambda success: Backend._finish_radio_append(b, success)
        before = list(session.source)
        result = Backend._on_radio_ready(b, {
            'files': ['continuation'], 'owner': 'autoplay', 'generation': 1,
            'freshness': Backend._context_shuffle_freshness(b),
        })
        self.assertTrue(result)
        self.assertIsNotNone(b._queue_session)
        self.assertEqual(b._queue_session.source[:3], before)
        self.assertEqual(b._queue_session.files(b._queue_session.order()),
                         ('current', 'next', 'continuation'))
        self.assertEqual(b._queue_session.files(b._queue_session.source),
                         ('current', 'next', 'filtered-original', 'continuation'))
        self.assertEqual(b._queue_session.files(b._queue_session.materialized),
                         tuple(s['file'] for s in b._queue))
        self.assertEqual(b._song['file'], 'current')
