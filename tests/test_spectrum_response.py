import io
import unittest
import numpy as np
from ampere.spectrum import SpectrumTap, RATE, HOP, BANDS

class CaptureFixture:
    def __init__(self, pcm):
        self.stdout = io.BytesIO(pcm)
    def terminate(self): pass
    def wait(self, timeout=None): return 0

class SpectrumResponseTests(unittest.TestCase):
    def test_low_bass_attack_reaches_display_data_within_two_hops(self):
        silence = np.zeros(HOP * 10)
        t = np.arange(HOP * 10) / RATE
        tone = 0.5 * np.sin(2 * np.pi * 60 * t)
        pcm = (np.concatenate([silence, tone]) * 32767).astype(np.int16).tobytes()
        tap = SpectrumTap()
        tap._spawn = lambda: CaptureFixture(pcm)
        frames = []
        def receive(bands):
            frames.append(bands)
            if len(frames) == 20: tap._running.clear()
        tap._callback = receive
        tap._running.set()
        tap._run()
        self.assertEqual(20, len(frames))
        self.assertTrue(all(len(f) == BANDS for f in frames))
        self.assertTrue(all(max(f) == 0 for f in frames[:10]))
        attack = next(i for i,f in enumerate(frames) if max(f[:4]) > 0.5)
        self.assertLessEqual((attack - 9) * HOP / RATE, 0.034)

    def test_repeated_bass_hits_above_sustained_bass_all_trigger(self):
        for frequency in (45, 60, 90):
            t = np.arange(RATE * 3) / RATE
            starts = np.arange(.5, 2.8, .25)
            gain = np.full(t.size, .25)
            for start in starts:
                gain[(t >= start) & (t < start + .075)] = .5
            pcm = (gain * np.sin(2*np.pi*frequency*t)*32767).astype(np.int16).tobytes()
            frames = self.capture(pcm)
            for start in starts:
                hits = [(i+1)*HOP/RATE-start for i,f in enumerate(frames)
                        if start <= (i+1)*HOP/RATE < start+.05 and f.punch >= .25]
                self.assertTrue(hits, (frequency, start))
                self.assertLessEqual(min(hits), .025)

    def test_sustained_tone_does_not_keep_flashing(self):
        for frequency in (45, 60, 90):
            t = np.arange(RATE * 2) / RATE
            pcm = (.5*np.sin(2*np.pi*frequency*t)*32767).astype(np.int16).tobytes()
            frames = self.capture(pcm)
            self.assertLess(max(f.punch for f in frames[int(RATE/HOP):]), .25)

    def test_high_frequency_bursts_do_not_flash_even_over_steady_bass(self):
        t = np.arange(RATE * 2) / RATE
        envelope = ((t % .25) < .075).astype(float)
        for frequency in (350, 1000, 6000):
            for bass in (0, .2):
                audio = .5*envelope*np.sin(2*np.pi*frequency*t) + bass*np.sin(2*np.pi*60*t)
                frames = self.capture((audio*32767).astype(np.int16).tobytes())
                self.assertEqual(0, sum(f.punch > 0 for f in frames[int(.3*RATE/HOP):]), (frequency,bass))

    def test_one_low_end_hit_has_one_flash(self):
        t = np.arange(RATE * 2) / RATE
        envelope = ((t >= .5) & (t < .65)).astype(float)
        frames = self.capture((.5*envelope*np.sin(2*np.pi*60*t)*32767).astype(np.int16).tobytes())
        self.assertEqual(1, sum(f.punch > 0 for f in frames))

    def capture(self, pcm):
        tap = SpectrumTap()
        tap._spawn = lambda: CaptureFixture(pcm)
        frames = []
        def receive(frame):
            frames.append(frame)
            if len(frames) >= len(pcm)//(HOP*2): tap._running.clear()
        tap._callback = receive
        tap._running.set()
        tap._run()
        return frames
