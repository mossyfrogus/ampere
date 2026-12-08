import json
import tempfile
import unittest
from pathlib import Path
from tests.test_context_shuffle import ContextShuffleTests
from ampere.mpdclient import Backend


class QueueResumeTests(unittest.TestCase):
    def backend(self, path, files=('b', 'a', 'b', 'extra')):
        backend = ContextShuffleTests().backend()
        backend._queue_resume_path = path
        backend._queue_resume_pending = True
        backend._queue_resume_dirty = False
        backend._queue_resume_signature = None
        backend._queue_resume_saved = None
        backend._defined_queue_active = False
        backend._defined_queue_kind = 'unknown'
        backend._defined_queue_files = ()
        backend._queue = [{'file':f, 'id':i+100} for i,f in enumerate(files)]
        return backend

    def save(self, path):
        b = self.backend(path)
        Backend._reconcile_queue_resume(b)
        Backend._record_queue_context(b, 'replace', {
            'queueContext':'playlist', 'authoredFiles':['a','b','b']})
        b._context_shuffle_mode = 'smart'
        b._smart_queue_entry_ids = {'103'}
        Backend._reconcile_queue_resume(b)
        return b

    def test_restart_restores_mode_source_duplicates_and_recommendation(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'resume.json'
            self.save(path)
            b = self.backend(path)
            b._queue[-1]['id'] = 999 # MPD may allocate new IDs after its restart.
            Backend._reconcile_queue_resume(b)
            self.assertEqual('smart', b.contextShuffleMode)
            self.assertTrue(b._smart_shuffle_available())
            self.assertEqual(('a','b','b'), b._defined_queue_files)
            self.assertEqual({'999'}, b._smart_queue_entry_ids)
            self.assertEqual([], b.restore_intents) # No queue rebuild on recovery.

    def test_mismatched_queue_does_not_inherit_context(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'resume.json'
            self.save(path)
            b = self.backend(path, ('a','b'))
            Backend._reconcile_queue_resume(b)
            self.assertEqual('off', b.contextShuffleMode)
            self.assertFalse(b._smart_shuffle_available())

    def test_mode_changes_persist_and_playhead_changes_keep_context(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'resume.json'
            b = self.save(path)
            b._queue_pos = 2
            Backend._reconcile_queue_resume(b)
            b._set_context_shuffle_mode('standard')
            self.assertEqual('standard', json.loads(path.read_text())['mode'])
            restored = self.backend(path)
            Backend._reconcile_queue_resume(restored)
            self.assertTrue(restored._smart_shuffle_available())
            self.assertEqual('standard', restored.contextShuffleMode)

    def test_corrupt_record_and_external_replacement_fail_closed(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'resume.json'
            path.write_text('{broken')
            b = self.backend(path)
            Backend._reconcile_queue_resume(b)
            self.assertFalse(b._smart_shuffle_available())
            b = self.save(path)
            b._queue = [{'id':9,'file':'unrelated'}]
            Backend._reconcile_queue_resume(b)
            self.assertEqual('off', b.contextShuffleMode)
            self.assertFalse(b._smart_shuffle_available())

    def test_unverified_mutation_does_not_save_stale_queue_with_new_context(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'resume.json'
            b = self.save(path)
            prior = path.read_text()
            Backend._record_queue_context(b, 'replace', {
                'queueContext':'playlist', 'files':['new','list']})
            b._set_context_shuffle_mode('standard')
            self.assertEqual(prior, path.read_text())

    def test_intermediate_owned_queue_snapshot_keeps_smart_context(self):
        from types import SimpleNamespace
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'resume.json'
            b = self.save(path)
            prior = path.read_text()
            b._queue_mutations = SimpleNamespace(active_owner='shuffle')
            b._queue = [{'id':100,'file':'b'}] # MPD delete-before-add snapshot
            Backend._reconcile_queue_resume(b)
            self.assertEqual('smart', b.contextShuffleMode)
            self.assertTrue(b._smart_shuffle_available())
            self.assertEqual(prior, path.read_text())
            Backend._record_queue_context(b, 'replace-upcoming', {'preserveQueueContext':True})
            b._queue_mutations.active_owner = None
            b._queue += [{'id':110,'file':'a'}]
            Backend._reconcile_queue_resume(b)
            self.assertEqual('smart', b.contextShuffleMode)
            self.assertEqual(['b','a'], json.loads(path.read_text())['queue'])
