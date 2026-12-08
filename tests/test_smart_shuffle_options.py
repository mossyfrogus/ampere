import unittest

from ampere.smartmix import (
    SMART_SHUFFLE_DEFAULTS, SmartMixPlanner, normalize_shuffle_options,
)


def song(file, genre="Rock", artist=None, **extra):
    return dict(file=file, title=file, artist=artist or file,
                genre=genre, **extra)


class CollectionRecommendationsTests(unittest.TestCase):
    def select(self, authored, candidates, **kwargs):
        return [s["file"] for s in SmartMixPlanner().select_collection(
            authored, candidates, options=kwargs.pop("options", {}), **kwargs)]

    def test_defaults_and_normalization_are_independent_and_bounded(self):
        for invalid in (None, [], "bad", 3):
            self.assertEqual(normalize_shuffle_options(invalid), SMART_SHUFFLE_DEFAULTS)
        self.assertEqual(normalize_shuffle_options({
            "genreVariety": -20, "musicalSimilarity": 99,
            "familiarity": True, "recommendationAmount": "2", "unknown": 4,
        }), dict(genreVariety=0, musicalSimilarity=3, familiarity=0,
                 recommendationAmount=1))
        for invalid in (float("nan"), float("inf"), 1.5, {}, None):
            self.assertEqual(normalize_shuffle_options({"musicalSimilarity": invalid})[
                "musicalSimilarity"], 1)
        result = normalize_shuffle_options({})
        result["familiarity"] = 3
        self.assertEqual(SMART_SHUFFLE_DEFAULTS["familiarity"], 0)

    def test_collection_includes_directions_beyond_first_song(self):
        authored = [song("rock"), song("jazz", "Jazz")]
        candidates = [song("r"), song("j", "Jazz"), song("country", "Country")]
        self.assertEqual(self.select(authored, candidates), ["r", "j"])
        self.assertEqual(self.select(list(reversed(authored)), candidates), ["r", "j"])

    def test_variety_increasingly_favors_underrepresented_collection_genres(self):
        authored = [song("r1"), song("r2"), song("r3"), song("j", "Jazz")]
        candidates = [song("common"), song("rare", "Jazz")]
        ranks = [self.select(authored, candidates, options={"genreVariety": level})
                 .index("rare") for level in range(4)]
        self.assertEqual(ranks, sorted(ranks, reverse=True))
        self.assertGreater(ranks[0], ranks[-1])

    def test_similarity_increasingly_favors_audio_closeness_independently(self):
        authored = [song("seed", artist="Seed")]
        candidates = [song("same-artist", artist="Seed"), song("sonic-match")]
        energies = {"seed": .5, "same-artist": 0, "sonic-match": .5}
        bpms = {"seed": 100, "same-artist": 150, "sonic-match": 100}
        ranks = [self.select(authored, candidates, energies=energies, bpms=bpms,
                            options={"musicalSimilarity": level}).index("sonic-match")
                 for level in range(4)]
        self.assertEqual(ranks, sorted(ranks, reverse=True))
        self.assertGreater(ranks[0], ranks[-1])

    def test_familiarity_independently_favors_plays_likes_and_ratings(self):
        for evidence in ({"counts": {"known": 20}}, {"liked": ["known"]},
                         {"ratings": {"known": 100}},
                         {"last_played": {"known": 1000}}):
            ranks = [self.select([song("seed")], [song("new"), song("known")],
                                options={"familiarity": level}, **evidence).index("known")
                     for level in range(4)]
            self.assertEqual(ranks, sorted(ranks, reverse=True))
            self.assertGreater(ranks[0], ranks[-1])

    def test_no_fit_never_pads_even_with_likes_and_maximum_variety(self):
        self.assertEqual(self.select([song("seed")],
            [song("other", "Country"), song("untagged", "")],
            liked=["other", "untagged"], options={"genreVariety": 3, "familiarity": 3}), [])
        self.assertEqual(self.select([song("seed", "")], [song("other", "")]), [])

    def test_audio_can_establish_fit_but_missing_or_invalid_audio_cannot(self):
        args = ([song("seed", "")], [song("other", "")])
        self.assertEqual(self.select(*args, energies={"seed": .5, "other": .5},
                                     bpms={"seed": 100, "other": 100},
                                     options={"genreVariety": 1}), ["other"])
        self.assertEqual(self.select(*args, energies={"seed": .5, "other": .5},
                                     options={"genreVariety": 1}), [])
        for bad in (None, "bad", float("nan"), float("inf"), -10):
            self.assertEqual(self.select(*args, energies={"seed": .5, "other": bad},
                                         bpms={"seed": 100, "other": bad},
                                         options={"genreVariety": 1}), [])

    def test_low_genre_variety_rejects_audio_only_cross_genre_matches(self):
        # Actual reported pair: Carnage vs It's Alive. Half/double tempo and
        # close energy must not establish genre compatibility on their own.
        for genre in ("", "Americana"):
            authored = [song("carnage", genre, artist="The White Buffalo")]
            candidates = [song("alive", "Rap Hip-Hop", artist="Tech N9ne")]
            for similarity in range(4):
                self.assertEqual(self.select(authored, candidates,
                    energies={"carnage": .701, "alive": .668},
                    bpms={"carnage": 144.8, "alive": 79.9},
                    options={"genreVariety": 0, "musicalSimilarity": similarity,
                             "recommendationAmount": 3}), [])

    def test_low_genre_variety_keeps_supported_matches_without_padding(self):
        authored = [song("seed", "Americana", artist="The White Buffalo")]
        candidates = [song("related", "Americana", artist="Other"),
                      song("same-artist", "", artist="The White Buffalo"),
                      song("unrelated", "Rap Hip-Hop", artist="Tech N9ne")]
        self.assertEqual(set(self.select(authored, candidates,
            energies={s["file"]: .7 for s in authored + candidates},
            bpms={s["file"]: 100 for s in authored + candidates}, limit=50)),
            {"related", "same-artist"})

    def test_missing_audio_neutral_for_all_similarity_settings(self):
        candidates = [song("first"), song("second")]
        for level in range(4):
            self.assertEqual(self.select([song("seed")], candidates,
                options={"musicalSimilarity": level}), ["first", "second"])

    def test_authored_recordings_and_siblings_dislikes_and_result_duplicates(self):
        seed = song("seed", artist="Artist", musicbrainz_trackid="recording")
        authored_sibling = {**song("sibling", artist="Artist"), "title": "seed (Live)"}
        disliked = song("disliked", artist="Other", musicbrainz_trackid="blocked")
        disliked_sibling = {**song("disliked-live", artist="Other"),
                            "title": "disliked (Live)"}
        good = song("good", musicbrainz_trackid="good-recording")
        candidates = [seed, authored_sibling,
                      song("recording-copy", musicbrainz_recordingid="recording"),
                      disliked, disliked_sibling,
                      song("blocked-copy", musicbrainz_recordingid="blocked"),
                      good, good, song("good-copy", musicbrainz_trackid="good-recording")]
        self.assertEqual(self.select([seed], candidates, disliked=["disliked"]), ["good"])

    def test_limits_malformed_rows_and_amount_do_not_mutate_inputs(self):
        authored, candidates = [song("seed")], [song("first"), song("second")]
        before = [dict(s) for s in authored + candidates]
        self.assertEqual(self.select(authored, [None, {}, *candidates], limit=1), ["first"])
        for limit in (0, -1, "bad", None):
            self.assertEqual(self.select(authored, candidates, limit=limit), [])
        self.assertEqual(self.select([], candidates), [])
        self.assertEqual(self.select(authored, candidates, options={"recommendationAmount": 0}),
                         self.select(authored, candidates, options={"recommendationAmount": 3}))
        self.assertEqual(authored + candidates, before)


if __name__ == "__main__":
    unittest.main()
