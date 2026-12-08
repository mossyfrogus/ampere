import tempfile
import unittest
from pathlib import Path
from PySide6.QtCore import QObject
from ampere.settings import SettingsRepository
from ampere.mpdclient import Backend
from ampere.smartmix import SMART_SHUFFLE_DEFAULTS

class SmartShuffleSettingsTests(unittest.TestCase):
    def test_options_survive_reload_and_unrelated_patch(self):
        with tempfile.TemporaryDirectory() as directory:
            path=Path(directory)/'settings.json'
            repo=SettingsRepository(path)
            self.assertEqual({}, repo.load()['smart_shuffle_options'])
            options=dict(genreVariety=3,musicalSimilarity=2,recommendationAmount=0,familiarity=1)
            self.assertTrue(repo.try_patch({'smart_shuffle_options':options}).success)
            self.assertTrue(repo.try_patch({'crossfade_base':4}).success)
            self.assertEqual(options, SettingsRepository(path).load()['smart_shuffle_options'])

    def test_setter_publishes_only_after_successful_save(self):
        b=Backend.__new__(Backend);QObject.__init__(b)
        b._smart_shuffle_options=dict(SMART_SHUFFLE_DEFAULTS)
        b._handle_settings_save_result=lambda result: result.success
        result=type('Result',(),{'success':False,'error':'test'})()
        b._settings=type('Settings',(),{'try_patch':lambda self,patch:result})()
        b._settings_save_failed=False
        b._settings_save_failure_message=''
        self.assertFalse(b.setSmartShuffleOptions({'familiarity':3}))
        self.assertEqual(SMART_SHUFFLE_DEFAULTS,b.smartShuffleOptions)
        result.success=True
        self.assertTrue(b.setSmartShuffleOptions({'familiarity':3}))
        self.assertEqual(3,b.smartShuffleOptions['familiarity'])
