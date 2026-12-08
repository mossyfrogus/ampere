"""Realtime spectrum bands for the Ampere visualizer.

Taps the ampere_eq filter-chain sink monitor with parec, FFTs the stream,
and folds it into 28 log-spaced bands (40 Hz - 16 kHz) normalized 0..1
with auto-gain and attack/release smoothing.

CLI test: python -m ampere.spectrum  (ascii bars for 5 seconds)
"""

import math
import shutil
import subprocess
import threading
import time

import numpy as np

from .compat import audio_identity

DEVICE = audio_identity()[0] + ".monitor"
RATE = 44100
# Keep the bass-resolving FFT window, but advance every8.3ms. Overlap
# avoids waiting a whole67ms window before responding to a fresh attack.
CHUNK = 2940
HOP = 368
BANDS = 28
F_LO = 40.0
F_HI = 16000.0
ATTACK = 1.0            # smoothing coefficient when a band rises
RELEASE = 1.0 - math.exp(-HOP / (RATE * 0.09))  # 90ms visual release, formerly ~410ms
DB_FLOOR = -65.0        # dB below the ceiling that maps to 0
CEIL_DECAY = 0.9985 ** (HOP / CHUNK)     # per-frame decay of the auto-gain ceiling (slow)
CEIL_MIN = -50.0        # dBFS floor for the ceiling (silence doesn't animate)
RETRY_S = 3.0           # seconds between capture restarts


def _band_edges():
    """FFT-bin index edges for BANDS log-spaced bands over F_LO..F_HI."""
    freqs = np.fft.rfftfreq(CHUNK, 1.0 / RATE)
    edges_hz = np.geomspace(F_LO, F_HI, BANDS + 1)
    edges = np.searchsorted(freqs, edges_hz)
    # guarantee at least one bin per band (low bands are narrower than a bin)
    for i in range(1, len(edges)):
        if edges[i] <= edges[i - 1]:
            edges[i] = edges[i - 1] + 1
    return np.clip(edges, 0, len(freqs))


class SpectrumFrame(list):
    """Compatible band list carrying an unsmoothed bass onset."""
    def __init__(self, bands, punch=0.0):
        super().__init__(bands)
        self.punch = punch


class SpectrumTap:
    """Captures ampere_eq.monitor and streams 28 normalized band values.

    tap = SpectrumTap()
    tap.start(lambda bands: ...)   # bands: list of 28 floats in 0..1,
                                   # called ~120x/s from the capture thread
    tap.stop()
    """

    def __init__(self, device=DEVICE):
        self._device = device
        self._callback = None
        self._thread = None
        self._proc = None
        self._running = threading.Event()
        self._lock = threading.Lock()

    # -- public API ---------------------------------------------------------

    def start(self, callback):
        """Begin capture; callback(list_of_28_floats) fires per frame."""
        with self._lock:
            if self._running.is_set():
                return
            self._callback = callback
            self._running.set()
            self._thread = threading.Thread(
                target=self._run, name="SpectrumTap", daemon=True)
            self._thread.start()

    def stop(self):
        """Request capture shutdown without ever waiting on the GUI thread.

        SpectrumTap is owned from a Qt slot.  Waiting for parec and then
        joining its reader thread here used to block navigation for up to
        four seconds when the capture process was slow to exit.  Clearing the
        event and terminating the child is sufficient: the daemon reader owns
        final process cleanup and cannot hold application shutdown open.
        """
        with self._lock:
            if not self._running.is_set():
                return
            self._running.clear()
            proc = self._proc
            self._thread = None
        if proc is not None:
            try:
                proc.terminate()
            except Exception:
                pass

    # -- internals ----------------------------------------------------------

    def _kill_proc(self):
        proc = self._proc
        if proc is None:
            return
        try:
            proc.terminate()
            try:
                proc.wait(timeout=1.0)
            except subprocess.TimeoutExpired:
                proc.kill()
                try:
                    proc.wait(timeout=1.0)
                except subprocess.TimeoutExpired:
                    pass
        except Exception:
            pass

    def _spawn(self):
        cmd = [
            "parec",
            "--device=" + self._device,
            "--format=s16le",
            "--rate=%d" % RATE,
            "--channels=1",
            "--latency-msec=10",
            "--process-time-msec=5",
        ]
        if shutil.which("parec") is None:  # fallback, parec is the norm here
            cmd = [
                "pw-record",
                "--target", self._device,
                "--format", "s16",
                "--rate", str(RATE),
                "--channels", "1",
                "-",
            ]
        return subprocess.Popen(
            cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            bufsize=0)

    def _run(self):
        window = np.hanning(CHUNK).astype(np.float32)
        # normalize FFT so a full-scale sine ~ 0 dBFS in its band
        fft_scale = 2.0 / np.sum(window)
        edges = _band_edges()
        smoothed = np.zeros(BANDS, dtype=np.float32)
        previous_norm = np.zeros(BANDS, dtype=np.float32)
        bass_bins = (np.fft.rfftfreq(CHUNK, 1.0 / RATE) >= 35) & (np.fft.rfftfreq(CHUNK, 1.0 / RATE) <= 120)
        previous_bass_power = 0.0
        pulse_holdoff = 0
        ceiling = CEIL_MIN  # slow-adapting max band dB (auto-gain)
        nbytes = HOP * 2  # s16le mono; never accumulate an extra FFT window
        history = np.zeros(CHUNK, dtype=np.float32)

        while self._running.is_set():
            try:
                self._proc = self._spawn()
            except Exception:
                self._proc = None
            if self._proc is None or self._proc.stdout is None:
                self._sleep_retry()
                continue
            stdout = self._proc.stdout
            try:
                buf = b""
                while self._running.is_set():
                    data = stdout.read(nbytes - len(buf))
                    if not data:            # parec died / device gone
                        break
                    buf += data
                    if len(buf) < nbytes:
                        continue
                    samples = np.frombuffer(buf, dtype=np.int16)
                    buf = b""

                    history[:-HOP] = history[HOP:]
                    history[-HOP:] = samples.astype(np.float32) * (1.0 / 32768.0)
                    spec = np.abs(np.fft.rfft(history * window)) * fft_scale
                    power = spec * spec
                    # fold bins into log bands (mean power per band)
                    bands_db = np.empty(BANDS, dtype=np.float32)
                    for i in range(BANDS):
                        seg = power[edges[i]:edges[i + 1]]
                        p = float(seg.mean()) if seg.size else 0.0
                        bands_db[i] = 10.0 * math.log10(p + 1e-12)

                    # auto-gain: ceiling rises instantly, decays slowly
                    peak = float(bands_db.max())
                    ceiling = max(peak, ceiling * CEIL_DECAY +
                                  CEIL_MIN * (1.0 - CEIL_DECAY), CEIL_MIN)
                    norm = np.clip(
                        (bands_db - (ceiling + DB_FLOOR)) / -DB_FLOOR,
                        0.0, 1.0)

                    # Detect attacks BEFORE visual release smoothing. Repeated
                    # hits must not compete with the previous visual tail.
                    flux = float(np.maximum(norm[:4] - previous_norm[:4], 0).mean())
                    punch = min(1.0, max(0.0, flux - 0.008) * 16.0)
                    bass_power = float(power[bass_bins].sum())
                    bass_share = bass_power / (float(power.sum()) + 1e-12)
                    # Real low-end energy must rise, not just the normalized
                    # display values after a vocal/cymbal changes the ceiling.
                    pulse_holdoff = max(0, pulse_holdoff - HOP)
                    if (float(bands_db[:4].max()) < -60.0
                            or bass_share < 0.18
                            or bass_power <= previous_bass_power * 1.03
                            or punch < 0.25 or pulse_holdoff > 0):
                        punch = 0.0
                    else:
                        # Fire immediately; merge the following attack frames.
                        pulse_holdoff = int(RATE * 0.1)
                    previous_bass_power = bass_power
                    previous_norm[:] = norm

                    # per-band attack/release smoothing
                    rising = norm > smoothed
                    coeff = np.where(rising, ATTACK, RELEASE)
                    smoothed += coeff * (norm - smoothed)

                    cb = self._callback
                    if cb is not None:
                        try:
                            cb(SpectrumFrame((float(v) for v in smoothed), punch))
                        except Exception:
                            pass
            except Exception:
                pass
            finally:
                self._kill_proc()
                self._proc = None
            if self._running.is_set():
                smoothed[:] = 0.0
                history[:] = 0.0
                previous_norm[:] = 0.0
                previous_bass_power = 0.0
                pulse_holdoff = 0
                self._sleep_retry()

    def _sleep_retry(self):
        deadline = time.monotonic() + RETRY_S
        while self._running.is_set() and time.monotonic() < deadline:
            time.sleep(0.1)


# -- CLI test mode ------------------------------------------------------------

def _cli():
    blocks = " ▁▂▃▄▅▆▇█"

    def render(bands):
        line = "".join(
            blocks[min(int(v * (len(blocks) - 1) + 0.5), len(blocks) - 1)]
            for v in bands)
        print("|%s|" % line, flush=True)

    tap = SpectrumTap()
    tap.start(render)
    try:
        time.sleep(5.0)
    except KeyboardInterrupt:
        pass
    tap.stop()
    print("stopped.")


if __name__ == "__main__":
    _cli()
