"""Device profile saving and file imports never touch the live audio service."""
import copy
import json
import os
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from PySide6.QtCore import QUrl
from ampere.peq import EqManager, default_bands, parse_autoeq_file

class Signal:
    def __init__(self): self.messages = []
    def emit(self, *args): self.messages.append(args)

def manager(path):
    m = SimpleNamespace()
    m._profile = {"active":"Default", "variants":{"Default":{"preamp":0, "bands":default_bands()}}, "future":42}
    m._bands = default_bands()
    m._bands[1]["gain"] = 3
    m._preamp = -3
    m._tone = {"bass":0,"treble":0,"balance":0}
    m._dirty = True
    m._enabled = False
    m._editing = "Default"
    m._genre_override = None
    m._profile_path = lambda: path
    def persist(p,v): p.write_text(json.dumps(v)); return True
    m._persist_json = persist
    m.changed, m.errorOccurred = Signal(), Signal()
    m.pushes = 0
    def push(): m.pushes += 1
    m._schedule_push = push
    return m

class EQImportAndSaveTests(unittest.TestCase):
    def test_save_as_preserves_draft_and_old_profile(self):
        with TemporaryDirectory() as d:
            p=Path(d)/"device.json";m=manager(p);old=copy.deepcopy(m._profile)
            self.assertTrue(EqManager.saveProfileAs(m,"Headphones"))
            saved=json.loads(p.read_text())
            self.assertEqual(saved["variants"]["Default"],old["variants"]["Default"])
            self.assertEqual(saved["variants"]["Headphones"]["bands"][1]["gain"],3)
            self.assertEqual(saved["variants"]["Headphones"]["preamp"],-3)
            self.assertEqual(saved["future"],42)
            self.assertEqual(m._editing,"Headphones")
            self.assertFalse(m._dirty)
            self.assertEqual(m.pushes,0)
    def test_save_failure_or_duplicate_keeps_draft_and_profile(self):
        m=manager(Path("unused"));old=copy.deepcopy(m._profile)
        m._persist_json=lambda p,v:False
        self.assertFalse(EqManager.saveProfileAs(m,"New"))
        self.assertEqual(m._profile,old);self.assertTrue(m._dirty)
        self.assertFalse(EqManager.saveProfileAs(m,"Default"))
        self.assertEqual(m._profile,old)
    def test_flat_import_is_valid_and_does_not_write_profile(self):
        with TemporaryDirectory() as d:
            p=Path(d)/"input.txt";out=Path(d)/"device.json";m=manager(out)
            p.write_text("Preamp: -2 dB\nFilter 1: ON PK Fc 1000 Hz Gain 0 dB Q 1\n")
            self.assertTrue(EqManager.importFile(m,QUrl.fromLocalFile(str(p))))
            self.assertEqual(m._preamp,-2);self.assertTrue(m._dirty);self.assertTrue(m._enabled)
            self.assertEqual(m.pushes,1);self.assertFalse(out.exists())
    def test_invalid_import_preserves_all_audio_state(self):
        with TemporaryDirectory() as d:
            p=Path(d)/"bad.txt";m=manager(Path(d)/"device.json");old=copy.deepcopy(m._bands)
            p.write_text("Filter 1: ON PK Fc 1000 Hz Gain 3 dB Q 1\nFilter 2: ON PK Fc 99999 Hz Gain 3 dB Q 1")
            self.assertFalse(EqManager.importFile(m,QUrl.fromLocalFile(str(p))))
            self.assertEqual(m._bands,old);self.assertEqual(m._preamp,-3);self.assertEqual(m.pushes,0)
    def test_fifo_and_remote_urls_rejected_without_open(self):
        with TemporaryDirectory() as d:
            p=Path(d)/"pipe";os.mkfifo(p);m=manager(Path(d)/"device.json")
            self.assertFalse(EqManager.importFile(m,QUrl.fromLocalFile(str(p))))
            self.assertFalse(EqManager.importFile(m,QUrl("https://example.com/eq.txt")))
            self.assertEqual(m.pushes,0)
    def test_overcapacity_and_unsupported_filter_rejected(self):
        for text in ["Filter 1: ON HP Fc 80 Hz Gain 0 dB Q 1", "\n".join(f"Filter {i}: ON PK Fc 1000 Hz Gain 0 dB Q 1" for i in range(15))]:
            with self.assertRaises(ValueError): parse_autoeq_file(text)
    def test_shelves_and_preamp_preserved(self):
        pre,bands=parse_autoeq_file("Preamp: -4 dB\nFilter 1: ON LSC Fc 80 Hz Gain 4 dB Q 0.7\nFilter 2: ON HSC Fc 8000 Hz Gain -2 dB Q 0.7")
        self.assertEqual(pre,-4);self.assertEqual(bands[0]["gain"],4);self.assertEqual(bands[-1]["freq"],8000)
