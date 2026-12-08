import json
import tempfile
import threading
import unittest
from pathlib import Path
from unittest.mock import patch

from ampere.mpdclient import Backend
from ampere.queue_session import QueueSession
from ampere.queue_mutations import QueueMutationCoordinator
from tests import test_context_shuffle as fixtures


class QueueSessionTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)

    def backend(self, files):
        b = fixtures.ContextShuffleTests().backend()
        b._queue_resume_path = Path(self.directory.name) / 'resume.json'
        b._queue_resume_pending = False
        b._queue_resume_dirty = False
        b._queue_resume_signature = None
        b._queue_resume_saved = None
        b._queue_mutations = QueueMutationCoordinator()
        b._queue = []
        b._queue_pos = -1
        b._state = 'stop'
        b._song = {}
        b._repeat = b._single = False
        b._queue_session = None
        b.next_id = 1
        b.published = []
        b.fail = False
        def publish(kind, request, on_finished=None):
            request = Backend._prepare_queue_session_intent(b, kind, dict(request))
            b.published.append((kind, request))
            if b.fail:
                if on_finished: on_finished(False)
                return False
            new = []
            for file in request.get('files', ()):
                new.append({'id': b.next_id, 'file': file})
                b.next_id += 1
            if kind in ('insert-next', 'play-now'):
                new = [{'id': b.next_id, 'file': request['file']}]
                b.next_id += 1
                at = b._queue_pos + 1 if request.get('afterCurrent') else len(b._queue)
                b._queue[at:at] = new
                if kind == 'play-now':
                    b._queue_pos = at
                    b._state = 'play'
            elif kind == 'replace':
                b._queue = new
                b._queue_pos = 0 if new else -1
                b._state = 'play' if new else 'stop'
            elif kind == 'replace-upcoming':
                b._queue = b._queue[:b._queue_pos + 1] + new
            elif kind == 'append': b._queue.extend(new)
            elif kind == 'remove':
                ids = set(map(str, request['songIds']))
                b._queue = [s for s in b._queue if str(s['id']) not in ids]
            Backend._record_queue_context(b, kind, request)
            if on_finished: on_finished(True)
            Backend._reconcile_queue_resume(b)
            b._song = dict(b._queue[b._queue_pos]) if 0 <= b._queue_pos < len(b._queue) else {}
            if b._queue_session is not None:
                b._queue_session.observe(b._queue_pos)
                Backend._save_queue_resume(b)
            return True
        b._request_queue_intent = publish
        publish('replace', {'files': files, 'queueContext': 'defined', 'session': 'manual'})
        return b

    def test_full_pool_traversal_at_boundaries_and_restart(self):
        for count in (2000, 2001, 10000):
            with self.subTest(count=count):
                b = self.backend([f'f{i}' for i in range(count)])
                self.assertEqual(50, len(b._queue))
                seen = []
                # Exercise every refill, but write progress snapshots at the end:
                # disk durability has separate failure/restart tests.
                save = b._save_queue_resume
                b._queue_resume_saved = None
                with patch.object(Backend, '_save_queue_resume'):
                    for position in range(count):
                        b._queue_pos = position
                        b._song = dict(b._queue[position])
                        seen.append(b._queue[position]['file'])
                        Backend._maybe_queue_session_refill(b)
                        self.assertLessEqual(len(b._queue) - position - 1, 50)
                save()
                self.assertEqual([f'f{i}' for i in range(count)], seen)
                self.assertFalse(b._queue_session.remaining())
                saved = json.loads(b._queue_resume_path.read_text())
                restored = QueueSession.from_record(saved['selection'])
                restored.bind([dict(s, id=s['id'] + 100000) for s in b._queue])
                self.assertEqual(count, len(restored.source))

    def test_saved_modes_and_inactive_smart_choices_survive_restart(self):
        b = self.backend(['a', 'b', 'b', 'c'])
        staged = b._queue_session.clone()
        staged.capture_order('standard', ['c', 'b', 'b'])
        Backend._publish_queue_session(b, staged)
        expected = b._queue_session.files(b._queue_session.remaining())
        staged = b._queue_session.clone()
        staged.capture_order('smart', ['c', 'pick', 'b', 'b'])
        Backend._publish_queue_session(b, staged)
        b.cycleContextShuffle({'kind': 'queue'})
        self.assertNotIn('pick', [s['file'] for s in b._queue])
        b.cycleContextShuffle({'kind': 'queue'})
        self.assertEqual(['a', 'b', 'b', 'c'], [s['file'] for s in b._queue])
        # Restore from an actual version2 file with changed daemon IDs.
        b._queue_session = None
        b._queue_resume_pending = True
        b._queue = [dict(s, id=s['id'] + 100) for s in b._queue]
        Backend._reconcile_queue_resume(b)
        b._song = dict(b._queue[b._queue_pos])
        b.cycleContextShuffle({'kind': 'queue'})
        self.assertEqual(expected, tuple(s['file'] for s in b._queue[1:]))
        b.cycleContextShuffle({'kind': 'queue'})
        self.assertEqual(['a', 'c', 'pick', 'b', 'b'], [s['file'] for s in b._queue])
        self.assertEqual(1, len(b._smart_queue_entry_ids))

    def test_manual_remove_pick_and_append_preserve_mode_and_hidden_pool(self):
        b = self.backend(['a', 'b', 'c'])
        staged = b._queue_session.clone()
        staged.capture_order('smart', ['b', 'pick', 'c'])
        Backend._publish_queue_session(b, staged)
        pick = next(s['id'] for s in b._queue if s['file'] == 'pick')
        b._request_queue_intent('remove', {'songIds': [pick], 'manualQueueEdit': True})
        b.queueFiles(['manual'])
        self.assertEqual('smart', b.contextShuffleMode)
        for _ in range(4): b.cycleContextShuffle({'kind': 'queue'})
        self.assertEqual('smart', b.contextShuffleMode)
        self.assertNotIn('pick', [s['file'] for s in b._queue])
        self.assertIn('manual', [s['file'] for s in b._queue])

    def test_failed_publication_keeps_verified_mode_and_selection(self):
        b = self.backend(['a', 'b', 'c'])
        before = b._queue_resume_path.read_text()
        original = b._queue_session.to_record()
        staged = b._queue_session.clone()
        staged.capture_order('standard', ['c', 'b'])
        b.fail = True
        self.assertFalse(Backend._publish_queue_session(b, staged))
        self.assertEqual('off', b.contextShuffleMode)
        self.assertEqual(original, b._queue_session.to_record())
        self.assertEqual(before, b._queue_resume_path.read_text())

    def test_keep_next_clear_and_save_operate_on_hidden_pool(self):
        b = self.backend([f'f{i}' for i in range(100)])
        captured = []
        b._playlist_repository = type('R', (), {'snapshot': type('S', (), {'playlists': []})()})()
        b._request_generated_playlist_save = lambda *args, **kw: captured.append(args) or True
        self.assertTrue(b.saveQueueAs('entire'))
        self.assertEqual(100, len(captured[0][2]))
        self.assertTrue(b.keepNext(60))
        self.assertEqual(60, len(b._queue_session.remaining()))
        b.clearQueue()
        self.assertFalse(b._queue_session.remaining())

    def test_repeat_completion_and_nonrepeat_exhaustion(self):
        b = self.backend(['a', 'b', 'c'])
        b._queue_pos = 2
        b._queue_session.observe(2)
        b._state = 'stop'; b._song = {}
        self.assertFalse(Backend._complete_queue_session(b, 'play', 2, b._queue[2]['id']))
        b._queue_session.repeat = True
        self.assertTrue(Backend._complete_queue_session(b, 'play', 2, b._queue[2]['id']))
        self.assertEqual(1, b._queue_session.pass_number)
        self.assertEqual(['a', 'b', 'c'], [s['file'] for s in b._queue])
        b._queue_session.single = True
        b._state = 'stop'; b._song = {}
        self.assertFalse(Backend._complete_queue_session(b, 'play', 2, b._queue[2]['id']))

    def test_corrupt_session_and_atomic_save_failure_do_not_replace_record(self):
        b = self.backend(['a', 'b'])
        before = b._queue_resume_path.read_text()
        b._queue_session.revision += 1
        with patch('ampere.persistence.atomic_write_json', side_effect=OSError('disk')):
            Backend._save_queue_resume(b)
        self.assertEqual(before, b._queue_resume_path.read_text())
        record = b._queue_session.to_record(); record['source'] = ['missing']
        with self.assertRaises(ValueError): QueueSession.from_record(record)

    def test_async_resume_writer_coalesces_immutable_verified_records(self):
        b = self.backend(['a', 'b', 'c'])
        b._queue_resume_async = True
        b._queue_resume_write_lock = threading.Lock()
        b._queue_resume_write_pending = None
        b._queue_resume_writer_active = False
        b._queue_session.revision += 1
        Backend._save_queue_resume(b)
        b._queue_session.repeat = True
        Backend._save_queue_resume(b)
        self.assertEqual(1, len(b.started))
        # A later mutation cannot mutate the queued record's containers.
        b._queue_session.source.append(b._queue_session.add('not-verified'))
        b.started[0]()
        record = json.loads(b._queue_resume_path.read_text())
        self.assertTrue(record['selection']['repeat'])
        self.assertEqual(3, len(record['selection']['source']))
        self.assertFalse(b._queue_resume_writer_active)

    def test_normal_eligibility_does_not_remove_the_source_for_off(self):
        b = self.backend(['cur', 'allowed', 'disliked'])
        b._library.songs = [{'file': f} for f in ('cur', 'allowed', 'disliked')]
        b._disliked = ['disliked']
        self.assertTrue(b.cycleContextShuffle({'kind': 'queue'}))
        b.started[-1]()
        self.assertTrue(b._on_context_shuffle_ready(b._contextShuffleReady.payloads[-1]))
        self.assertEqual(['cur', 'allowed'], [s['file'] for s in b._queue])
        b._context_shuffle_returned_standard = True
        self.assertTrue(b.cycleContextShuffle({'kind': 'queue'}))
        self.assertEqual(['cur', 'allowed', 'disliked'], [s['file'] for s in b._queue])

    def test_write_ahead_recovery_before_and_after_daemon_commit(self):
        b = self.backend(['old-a', 'old-b'])
        request = Backend._prepare_queue_session_intent(b, 'replace', {
            'files': [f'new{i}' for i in range(200)], 'queueContext': 'defined'})
        Backend._write_queue_journal(b, request)
        b._queue_session = None
        b._queue_resume_pending = True
        Backend._reconcile_queue_resume(b)
        self.assertEqual(('old-a', 'old-b'), b._queue_session.files(b._queue_session.source))
        # Crash after MPD commit, before a primary state-file write.
        b._queue = [{'id': i + 800, 'file': file} for i, file in enumerate(request['files'])]
        b._queue_session = None
        b._queue_resume_pending = True
        Backend._reconcile_queue_resume(b)
        self.assertEqual(200, len(b._queue_session.source))
        self.assertEqual(50, len(b._queue_session.materialized))
        self.assertFalse(b._queue_resume_path.with_suffix('.pending.json').exists())

    def test_same_signature_journal_recovers_hidden_edit_and_failed_edit_discards_it(self):
        b = self.backend([f'f{i}' for i in range(100)])
        b.queueFiles(['prior-manual'])
        request = Backend._prepare_queue_session_intent(b, 'append', {
            'files': ['hidden'], 'manualQueueEdit': True})
        self.assertEqual((), request['files'])
        Backend._write_queue_journal(b, request)
        b._queue_session = None
        b._queue_resume_pending = True
        Backend._reconcile_queue_resume(b)
        self.assertIn('hidden', b._queue_session.files(b._queue_session.source))
        failed = Backend._prepare_queue_session_intent(b, 'append', {
            'files': ['failed-hidden'], 'manualQueueEdit': True})
        Backend._write_queue_journal(b, failed)
        Backend._discard_queue_journal(b, failed)
        b._queue_session = None
        b._queue_resume_pending = True
        Backend._reconcile_queue_resume(b)
        self.assertNotIn('failed-hidden', b._queue_session.files(b._queue_session.source))

    def test_committed_primary_progress_wins_over_same_token_pending(self):
        b = self.backend([f'f{i}' for i in range(100)])
        b.queueFiles(['prior'])
        request = Backend._prepare_queue_session_intent(b, 'append', {
            'files': ['hidden'], 'manualQueueEdit': True})
        Backend._write_queue_journal(b, request)
        pending_path = b._queue_resume_path.with_suffix('.pending.json')
        pending_bytes = pending_path.read_bytes()
        b._request_queue_intent('append', request)
        b._queue_session.observe(2)
        Backend._save_queue_resume(b)
        pending_path.write_bytes(pending_bytes)  # crash/failed unlink after primary save
        b._queue_session = None
        b._queue_resume_pending = True
        Backend._reconcile_queue_resume(b)
        self.assertTrue(set(b._queue_session.materialized[:3]) <= b._queue_session.consumed)

    def test_failed_connection_discards_unstarted_same_signature_journal(self):
        b = self.backend([f'f{i}' for i in range(100)])
        b.queueFiles(['prior'])
        request = Backend._prepare_queue_session_intent(b, 'append', {
            'files': ['failed-hidden'], 'manualQueueEdit': True})
        with patch('ampere.mpdclient.temporary_mpd_client', side_effect=OSError('offline')):
            result = Backend._execute_queue_intent(b, 'append', request)
        self.assertFalse(result['success'])
        pending = json.loads(b._queue_resume_path.with_suffix('.pending.json').read_text())
        self.assertNotEqual(request['queueJournalToken'], pending.get('journalToken'))
        self.assertNotIn('failed-hidden', [entry['file'] for entry in pending['selection']['entries'].values()])
        b._queue_session = None
        b._queue_resume_pending = True
        Backend._reconcile_queue_resume(b)
        self.assertNotIn('failed-hidden', b._queue_session.files(b._queue_session.source))

    def test_corrupt_mode_orders_are_rejected_as_invalid_records(self):
        record = QueueSession(['a']).to_record()
        record['orders'] = []
        with self.assertRaises(ValueError): QueueSession.from_record(record)

    def test_explicit_shuffle_keeps_full_source_and_shuffled_tail_for_off(self):
        b = self.backend(['old'])
        files = [f'f{i}' for i in range(100)]
        b._library.songs = [{'file': f} for f in files]
        b._disliked = []
        b._collapse_versions = lambda files: files
        b._drop_disliked = lambda files: list(files)
        b._request_soft_queue_intent = b._request_queue_intent
        self.assertTrue(b._shuffle_now(files))
        self.assertEqual(list(reversed(files))[:50], [song['file'] for song in b._queue])
        self.assertEqual(tuple(files), b._queue_session.files(b._queue_session.source))
        self.assertEqual(tuple(reversed(files[:-1])), b._queue_session.files(b._queue_session.remaining()))
        self.assertEqual('standard', b.contextShuffleMode)
        b._context_shuffle_returned_standard = True
        self.assertTrue(b.cycleContextShuffle({'kind': 'queue'}))
        self.assertEqual([files[-1], *files[:50]], [song['file'] for song in b._queue])
        self.assertEqual(tuple(files[:-1]), b._queue_session.files(b._queue_session.remaining()))

    def test_next_journal_preserves_previous_commit_while_primary_writer_lags(self):
        b = self.backend(['old-a', 'old-b'])
        first = Backend._prepare_queue_session_intent(b, 'replace', {
            'files': [f'first{i}' for i in range(100)], 'queueContext': 'defined'})
        Backend._write_queue_journal(b, first)
        # Daemon1 committed; its asynchronous primary write has not run.
        b._queue = [{'id': i + 800, 'file': f} for i, f in enumerate(first['files'])]
        second = Backend._prepare_queue_session_intent(b, 'replace', {
            'files': [f'second{i}' for i in range(200)], 'queueContext': 'defined'})
        Backend._write_queue_journal(b, second)
        # Crash before daemon2 mutates. The matching predecessor must survive.
        b._queue_session = None
        b._queue_resume_pending = True
        Backend._reconcile_queue_resume(b)
        self.assertIsNotNone(b._queue_session)
        self.assertEqual(100, len(b._queue_session.source))
        self.assertEqual('first0', b._queue_session.files(b._queue_session.source)[0])
