import unittest
from types import SimpleNamespace
from ampere.mpdclient import Backend


class PlainCrossfadeTests(unittest.TestCase):
    def test_explicit_plain_crossfade_disables_legacy_automix_atomically(self):
        for style in ('fade', 'blend'):
            for duration in (0, 4):
                requests = []
                owner = SimpleNamespace(
                    _automix_on=True, _mix_style=style, _xfade_base=4,
                    _transition_settings_desired=lambda: dict(automix_on=True, mix_style=style, xfade_base=4, mixrampdb=-17),
                    _request_transition_settings=lambda r: requests.append(r) or True,
                )
                owner._transition_target = lambda **kw: Backend._transition_target(owner, **kw)
                self.assertTrue(Backend.setPlainCrossfade(owner, duration))
                self.assertEqual(len(requests), 1)
                self.assertIsNone(requests[0]['delay'])
                self.assertEqual(requests[0]['crossfade'], duration)
                self.assertFalse(requests[0]['publish']['automix_on'])
                self.assertTrue(owner._automix_on)  # no state publication before engine success


if __name__ == '__main__':
    unittest.main()
