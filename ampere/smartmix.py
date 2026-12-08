"""Pure song selection and queue-order planning for Ampere's smart mix."""

from __future__ import annotations

import math
import random
import time
from collections.abc import Mapping, Sequence
from dataclasses import dataclass

from .intelligence import TrackFeatures, discovery_score, tempo_distance
from .beacon import recording_keys


SMART_SHUFFLE_DEFAULTS = {
    "genreVariety": 0, "musicalSimilarity": 1, "familiarity": 0,
    "recommendationAmount": 1,
}


def normalize_shuffle_options(options: object) -> dict[str, int]:
    """Return independent, bounded controls; malformed values use defaults."""
    options = options if isinstance(options, Mapping) else {}
    return {key: min(3, max(0, value))
            if isinstance(value := options.get(key, default), int)
            and not isinstance(value, bool) else default
            for key, default in SMART_SHUFFLE_DEFAULTS.items()}


@dataclass(frozen=True)
class QueueOrderPlan:
    start: int
    frontier: int
    songs: tuple[Mapping, ...] = ()

    @property
    def reorderable(self) -> bool:
        return len(self.songs) >= 3


class SmartMixPlanner:
    """Select discovery-forward songs and order a bounded queue window."""

    def __init__(self, *, rng: random.Random | None = None, clock=time.time):
        self._rng = rng or random.Random()
        self._clock = clock

    def select_collection(self, authored: Sequence[Mapping],
                          songs: Sequence[Mapping], *, options: Mapping,
                          counts: Mapping | None = None,
                          ratings: Mapping | None = None,
                          last_played: Mapping | None = None,
                          energies: Mapping | None = None,
                          bpms: Mapping | None = None,
                          liked: Sequence[str] = (),
                          disliked: Sequence[str] = (),
                          limit: int = 50) -> list[Mapping]:
        """Recommend against the entire authored collection, without changing it.

        Genre variety rewards underrepresented/adjacent genres inside a fitted
        pool. Similarity independently strengthens measured sonic closeness;
        familiarity shifts from discovery toward known/liked music. Missing
        measurements contribute no sonic preference. No directory taxonomy or
        unrelated padding is used. Stable ties preserve catalog order.
        """
        if not isinstance(limit, int) or limit <= 0:
            return []
        authored = [s for s in authored if isinstance(s, Mapping) and s.get("file")]
        songs = [s for s in songs if isinstance(s, Mapping) and s.get("file")]
        if not authored:
            return []
        options = normalize_shuffle_options(options)
        counts, ratings, last_played = counts or {}, ratings or {}, last_played or {}
        energies, bpms = energies or {}, bpms or {}
        liked, disliked = set(liked), set(disliked)
        blocked_files = {str(s["file"]) for s in authored} | disliked
        blocked_keys = set()
        for song in [*authored, *songs]:
            if str(song["file"]) in blocked_files:
                blocked_keys.update(recording_keys(song))

        def number(value):
            try:
                value = float(value)
                return value if math.isfinite(value) else None
            except (TypeError, ValueError, OverflowError):
                return None

        def audio(song):
            file = str(song["file"])
            energy, bpm = number(energies.get(file)), number(bpms.get(file))
            return (energy if energy is not None and 0 <= energy <= 1 else None,
                    bpm if bpm is not None and bpm > 0 else None)

        profiles = [(self._genre_keys(s), str(s.get("artist") or "").casefold(),
                     *audio(s)) for s in authored]
        genre_counts: dict[str, int] = {}
        for genres, *_ in profiles:
            for genre in genres:
                genre_counts[genre] = genre_counts.get(genre, 0) + 1
        candidates = []
        for song in songs:
            file = str(song["file"])
            keys = recording_keys(song)
            if file in blocked_files or keys & blocked_keys:
                continue
            genres = self._genre_keys(song)
            artist = str(song.get("artist") or "").casefold()
            energy, bpm = audio(song)
            genre_fit = artist_fit = 0.0
            sonic = None
            audio_fit = False
            for anchor_genres, anchor_artist, anchor_energy, anchor_bpm in profiles:
                if genres and anchor_genres:
                    genre_fit = max(genre_fit, len(genres & anchor_genres)
                                    / len(genres | anchor_genres))
                artist_fit = max(artist_fit, float(bool(artist) and artist == anchor_artist))
                measurements = []
                if energy is not None and anchor_energy is not None:
                    measurements.append(1 - min(1.0, abs(energy - anchor_energy) * 2))
                if bpm is not None and anchor_bpm is not None:
                    measurements.append(1 - tempo_distance(anchor_bpm, bpm))
                if measurements:
                    closeness = sum(measurements) / len(measurements)
                    sonic = max(sonic, closeness) if sonic is not None else closeness
                    audio_fit |= len(measurements) == 2 and min(measurements) >= .7
            # Low variety is a genre boundary, not merely a ranking weight.
            # Similar energy/tempo (including half-time rap) cannot establish
            # genre compatibility, especially when the source lacks tags.
            if not (genre_fit or artist_fit or
                    (options["genreVariety"] > 0 and audio_fit)):
                continue
            # Rare authored genres and additional candidate genres widen the
            # collection's palette, while eligibility remains evidence-gated.
            variety = (sum(1 - genre_counts.get(g, 0) / len(authored)
                           for g in genres) / len(genres)) if genres else 0.0
            plays = max(0, number(counts.get(file)) or 0)
            rating = max(0, min(100, number(ratings.get(file)) or 0)) / 100
            familiar = max(min(1.0, math.log1p(plays) / math.log(21)),
                           float(file in liked), rating,
                           .25 if (number(last_played.get(file)) or 0) > 0 else 0)
            score = (.5 * genre_fit + .2 * artist_fit
                     + .3 * options["genreVariety"] * variety
                     + (.04 + .18 * options["musicalSimilarity"])
                     * (sonic - .5 if sonic is not None else 0)
                     + (-.12 + .18 * options["familiarity"]) * familiar)
            candidates.append((score, song, keys))
        candidates.sort(key=lambda item: -item[0])
        picks, seen_files, seen_keys = [], set(), set()
        for _, song, keys in candidates:
            file = str(song["file"])
            if file in seen_files or keys & seen_keys:
                continue
            picks.append(song)
            seen_files.add(file)
            seen_keys.update(keys)
            if len(picks) >= limit:
                break
        return picks

    def select(self, seed: Mapping, songs: Sequence[Mapping], *,
               counts: Mapping[str, int] | None = None,
               ratings: Mapping[str, object] | None = None,
               last_played: Mapping[str, object] | None = None,
               energies: Mapping[str, float] | None = None,
               bpms: Mapping[str, object] | None = None,
               liked: Sequence[str] = (), disliked: Sequence[str] = (),
               limit: int = 50) -> list[Mapping]:
        file = str(seed.get("file") or "")
        if not file or limit <= 0:
            return []
        counts, ratings = counts or {}, ratings or {}
        last_played, energies, bpms = last_played or {}, energies or {}, bpms or {}
        liked, disliked = set(liked), set(disliked)
        seed_genres = self._genre_keys(seed)
        seed_artist = str(seed.get("artist") or "").casefold()
        seed_energy = energies.get(file)
        seed_bpm = self._number(bpms.get(file))
        now = self._clock()
        candidates = []
        for song in songs:
            candidate = str(song.get("file") or "")
            if not candidate or candidate == file or candidate in disliked:
                continue
            # Folder paths express Iann's storage system, not musical genre.
            # Fit comes only from normalized embedded metadata and analyzed
            # audio evidence; an untagged track remains eligible at the quiet
            # baseline rather than inheriting meaning from its directory.
            compatibility = .18
            candidate_genres = self._genre_keys(song)
            if seed_genres and candidate_genres:
                shared = len(seed_genres & candidate_genres)
                total = len(seed_genres | candidate_genres)
                compatibility += .46 * (shared / max(1, total))
            if seed_artist and str(song.get("artist") or "").casefold() == seed_artist:
                compatibility += .12
            energy = energies.get(candidate)
            if energy is not None and seed_energy is not None:
                compatibility += .18 * (
                    1 - min(1.0, abs(energy - seed_energy) * 2))
            bpm = self._number(bpms.get(candidate))
            if bpm and seed_bpm:
                compatibility += .12 * (1 - tempo_distance(seed_bpm, bpm))
            rating = self._integer(ratings.get(candidate))
            last = self._number(last_played.get(candidate))
            feature = TrackFeatures(
                candidate, artist=song.get("artist", ""),
                title=song.get("title", ""), album=song.get("album", ""),
                energy=energy, bpm=bpm, plays=counts.get(candidate, 0),
                rating=rating, last_played=last,
                liked=candidate in liked)
            # Smart Shuffle is FIT + FLOW, not discovery radio.  The old
            # composite let obscurity and age outweigh compatibility, so an
            # unrelated unplayed song could beat a familiar strong match.
            # Keep rediscovery as a bounded secondary signal inside the
            # fitted pool; the planner below owns Flow after selection.
            discovery, _ = discovery_score(
                feature, now=now, compatibility=0.0, rng=self._rng)
            fit = min(1.0, compatibility)
            discovery = min(1.0, max(0.0, discovery))
            score = .80 * fit + .20 * discovery
            candidates.append((score, song))
        candidates.sort(key=lambda pair: -pair[0])
        picks, recent_artists, deferred = [], [], []
        for _, song in candidates:
            if len(picks) >= limit:
                break
            artist = str(song.get("artist") or "").casefold()
            if artist and artist in recent_artists:
                deferred.append(song)
                continue
            picks.append(song)
            recent_artists = (recent_artists + [artist])[-2:]
        picks.extend(deferred[:max(0, limit - len(picks))])
        return picks

    def order_window(self, queue: Sequence[Mapping], *, queue_pos: int,
                     frontier: int, window_size: int,
                     energies: Mapping[str, float] | None = None,
                     bpms: Mapping[str, float] | None = None,
                     arc: bool = False, fresh: bool = False) -> QueueOrderPlan:
        energies, bpms = energies or {}, bpms or {}
        start = max(queue_pos, frontier)
        window = list(queue[start + 1:start + 1 + window_size])
        if len(window) < 3:
            return QueueOrderPlan(start, len(queue))
        anchor = str(queue[start].get("file") or "") if start >= 0 else ""
        current_energy = energies.get(anchor, .5) if anchor else .5
        current_bpm = bpms.get(anchor)
        previous = queue[start] if 0 <= start < len(queue) else None
        low, high = min(.35, current_energy), max(.8, current_energy)
        pending, ordered, recent_artists = list(window), [], []
        for index in range(len(window)):
            target = self._target(index, len(window), current_energy,
                                  low, high, arc)
            best = min(pending, key=lambda song: self._order_cost(
                song, target=target, current_bpm=current_bpm,
                recent_artists=recent_artists, energies=energies, bpms=bpms,
                previous=previous, fresh=fresh))
            pending.remove(best)
            ordered.append(best)
            file = str(best.get("file") or "")
            current_energy = energies.get(file, .5)
            current_bpm = bpms.get(file) or current_bpm
            previous = best
            artist = str(best.get("artist") or "").casefold()
            recent_artists = (recent_artists + [artist])[-2:]
        return QueueOrderPlan(start, start + len(window), tuple(ordered))

    def _order_cost(self, song, *, target, current_bpm, recent_artists,
                    energies, bpms, previous, fresh):
        file = str(song.get("file") or "")
        cost = abs(energies.get(file, .5) - target)
        bpm = bpms.get(file)
        if bpm and current_bpm and bpm > 0 and current_bpm > 0:
            cost += .12 * min(1.0, abs(math.log2(bpm / current_bpm)))
        else:
            cost += .06
        artist = str(song.get("artist") or "").casefold()
        if artist and artist in recent_artists:
            cost += .5
        previous_genres = self._genre_keys(previous or {})
        candidate_genres = self._genre_keys(song)
        if previous_genres and candidate_genres:
            cost += (-.08 if previous_genres & candidate_genres else .12)
        cost += .04 * self._rng.random() * (2.0 if fresh else 1.0)
        return cost

    @staticmethod
    def _genre_keys(song: Mapping) -> frozenset[str]:
        """Normalize embedded genre frames without inventing path taxonomy."""
        raw = song.get("genres") or song.get("genre") or ()
        values = raw if isinstance(raw, (list, tuple)) else (raw,)
        keys: set[str] = set()
        for value in values:
            for part in str(value or "").split(";"):
                key = " ".join(part.split()).strip().casefold()
                if key:
                    keys.add(key)
        return frozenset(keys)

    @staticmethod
    def _target(index, length, current, low, high, arc):
        if not arc:
            return current
        position = (index + 1) / (length + 1)
        phase = (math.sin(math.pi * min(1.0, position / .55 * .5))
                 if position <= .55 else
                 math.sin(math.pi * (.5 + .5 * (position - .55) / .45)))
        return low + (high - low) * phase

    @staticmethod
    def _number(value) -> float:
        try:
            return float(value or 0)
        except (TypeError, ValueError):
            return 0.0

    @staticmethod
    def _integer(value) -> int:
        try:
            return int(value or 0)
        except (TypeError, ValueError):
            return 0
