"""Album boundary policy and cancellable, natural-end inter-track pauses.

MPD's one-shot single mode stops at EOF without cutting the recording. Its
automatic reset is the evidence distinguishing EOF from an ordinary stop.
This controller deliberately does not borrow repeat, random, or consume modes.
"""
from dataclasses import dataclass
import threading
import time

GAP_SECONDS = 0.5


@dataclass(frozen=True)
class BoundaryPolicy:
    album: bool
    crossfade: int
    pause: bool


def boundary_policy(*, queue, position, authored, album_context, shuffle,
                    base, gapless=True, album_gapless=True,
                    album_crossfade=False):
    album = False
    if album_context and shuffle == "off" and 0 <= position < len(queue) - 1:
        pair = (queue[position].get("file"), queue[position + 1].get("file"))
        album = any(pair == (a, b) for a, b in zip(authored, authored[1:]))
    fade = (max(0, int(base)) or 4) if album and album_crossfade else (
        0 if album else max(0, int(base)))
    seamless = album_gapless if album else gapless
    return BoundaryPolicy(album, fade, not seamless and fade == 0)


class GapPauseJob:
    """One owned boundary, executed entirely on a worker's MPD connection."""
    def __init__(self, song_id, next_id, *, clock=time.monotonic):
        self.song_id, self.next_id = str(song_id), str(next_id)
        self.cancelled = threading.Event()
        self.done = threading.Event()
        self.owns_single = False
        self.clock = clock
        self.message = ""

    def cancel(self):
        self.cancelled.set()

    def cancel_and_wait(self):
        self.cancel()
        if not self.done.wait(6):
            raise RuntimeError("Waiting for the inter-track pause to release playback")

    @staticmethod
    def incompatible(status):
        return (status.get("repeat", "0") != "0"
                or status.get("random", "0") != "0"
                or status.get("consume", "0") != "0")

    def run(self, cli):
        try:
            initial = cli.status()
            if (self.cancelled.is_set() or initial.get("state") != "play"
                    or str(initial.get("songid")) != self.song_id
                    or str(initial.get("nextsongid")) != self.next_id
                    or initial.get("single", "0") != "0"
                    or self.incompatible(initial)
                    or float(initial.get("xfade", 0)) != 0):
                if self.incompatible(initial):
                    self.message = "Short pauses are unavailable while repeat, MPD random, or consume mode is on."
                return False
            version = initial.get("playlist")
            duration = float(initial.get("duration", 0))
            elapsed = float(initial.get("elapsed", 0))
            if duration <= 0 or elapsed >= duration:
                return False
            expected_end = self.clock() + duration - elapsed
            cli.single("oneshot")
            self.owns_single = True
            while not self.cancelled.wait(0.05):
                status = cli.status()
                if (status.get("playlist") != version or self.incompatible(status)
                        or float(status.get("xfade", 0)) != 0):
                    return False
                state, single = status.get("state"), status.get("single", "0")
                if state == "pause" and single == "0":
                    # External stop does not consume oneshot. Also require EOF
                    # timing so an external single-off/stop is not a resume cue.
                    self.owns_single = False
                    if self.clock() < expected_end - 0.2:
                        return False
                    stopped_id = str(status.get("songid", ""))
                    if (stopped_id != self.next_id
                            or float(status.get("elapsed", 0)) != 0):
                        return False
                    if self.cancelled.wait(GAP_SECONDS):
                        return False
                    check = cli.status()
                    if (self.cancelled.is_set() or check.get("state") != "pause"
                            or str(check.get("songid", "")) != stopped_id
                            or float(check.get("elapsed", 0)) != 0
                            or check.get("playlist") != version
                            or check.get("single", "0") != "0"
                            or self.incompatible(check)):
                        return False
                    cli.pause(0)
                    return True
                if (state != "play" or single != "oneshot"
                        or str(status.get("songid")) != self.song_id):
                    return False
                # Detect seeks even when they came from another MPD client.
                predicted = duration - max(0, expected_end - self.clock())
                if abs(float(status.get("elapsed", 0)) - predicted) > 0.75:
                    return False
            return False
        except Exception as exc:
            self.message = f"Inter-track pause could not be applied: {exc}"
            return False
        finally:
            if self.owns_single:
                try:
                    # Release only our one-shot mode, never overwrite a user's
                    # repeat-one choice or another client's changed setting.
                    if cli.status().get("single") == "oneshot":
                        cli.single("0")
                except Exception as exc:
                    self.message = f"Inter-track pause cleanup failed: {exc}"
            self.owns_single = False
            self.done.set()
