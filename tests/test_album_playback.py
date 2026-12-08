"""Boundary policy and owned EOF pauses without real audio or user settings."""
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
import contextlib

from ampere.album_playback import GapPauseJob, boundary_policy
from ampere.settings import SettingsRepository
from ampere.mpdclient import Backend


class Clock:
    value = 0.0
    def __call__(self): return self.value


class Event:
    def __init__(self, clock, hook=None):
        self.clock, self.hook, self.flag = clock, hook, False
    def set(self): self.flag = True
    def is_set(self): return self.flag
    def wait(self, seconds):
        self.clock.value += seconds
        if self.hook: self.hook(seconds)
        return self.flag


class Daemon:
    """Real MPD 0.24 EOF behavior: pause at next ID, zero elapsed, single0."""
    def __init__(self, clock):
        self.clock, self.commands = clock, []
        self.single_mode, self.override = "0", {}
    def status(self):
        ended = self.clock() >= 0.1
        if ended and self.single_mode == "oneshot": self.single_mode = "0"
        return dict({"state": "pause" if ended else "play",
                     "songid": "2" if ended else "1", "nextsongid":"2",
                     "elapsed": "0" if ended else str(1.9 + self.clock()),
                     "duration":"2", "single":self.single_mode,
                     "repeat":"0", "random":"0", "consume":"0",
                     "playlist":"7", "xfade":"0"}, **self.override)
    def single(self, value):
        self.commands.append(("single", value)); self.single_mode = value
    def pause(self, value): self.commands.append(("pause", value, self.clock()))


class AlbumPlaybackTests(unittest.TestCase):
    def policy(self, **changes):
        args = dict(queue=[{"file":"a"},{"file":"b"},{"file":"c"}],
                    position=0, authored=("a","b","c"), album_context=True,
                    shuffle="off", base=4)
        args.update(changes)
        return boundary_policy(**args)

    def test_straight_album_preserves_order_and_disables_only_effective_fade(self):
        p = self.policy()
        self.assertTrue(p.album); self.assertEqual(p.crossfade,0)
        self.assertFalse(p.pause)
        self.assertEqual(self.policy(shuffle="standard").crossfade,4)
        self.assertEqual(self.policy(shuffle="smart").crossfade,4)
        self.assertEqual(self.policy(album_context=False).crossfade,4)
        self.assertEqual(self.policy(authored=("b","a","c")).crossfade,4)
        self.assertEqual(self.policy(position=2).crossfade,4)

    def test_album_overrides_global_and_explicit_crossfade_overrides_pause(self):
        self.assertFalse(self.policy(gapless=False).pause)
        self.assertTrue(self.policy(album_gapless=False).pause)
        self.assertFalse(self.policy(album_gapless=False,album_crossfade=True).pause)
        self.assertEqual(self.policy(base=0,album_crossfade=True).crossfade,4)
        self.assertTrue(self.policy(album_context=False,base=0,gapless=False).pause)
        self.assertFalse(self.policy(album_context=False,base=4,gapless=False).pause)

    def test_preferences_roundtrip_in_temporary_file(self):
        with tempfile.TemporaryDirectory() as d:
            repo = SettingsRepository(Path(d)/"settings.json")
            values = repo.load()
            self.assertTrue(values["gapless_enabled"])
            self.assertTrue(values["album_gapless_enabled"])
            self.assertFalse(values["album_crossfade_enabled"])
            self.assertTrue(repo.try_patch({"gapless_enabled":False,
                "album_gapless_enabled":False,"album_crossfade_enabled":True}).success)
            values=repo.load()
            self.assertFalse(values["gapless_enabled"])
            self.assertFalse(values["album_gapless_enabled"])
            self.assertTrue(values["album_crossfade_enabled"])
            self.assertEqual(values["crossfade_base"],4)

    def setup_job(self, hook=None):
        clock=Clock(); daemon=Daemon(clock); job=GapPauseJob(1,2,clock=clock)
        job.cancelled=Event(clock, (lambda seconds:hook(seconds,job,daemon)) if hook else None)
        return job,daemon

    def test_natural_end_full_track_then_half_second_pause(self):
        job,daemon=self.setup_job()
        self.assertTrue(job.run(daemon))
        self.assertEqual(daemon.commands[0],("single","oneshot"))
        self.assertEqual(daemon.commands[1][:2],("pause",0))
        self.assertAlmostEqual(daemon.commands[1][2],0.6)
        self.assertTrue(job.done.is_set());self.assertFalse(job.owns_single)

    def test_cancel_during_gap_never_resumes(self):
        job,daemon=self.setup_job(lambda seconds,j,d:j.cancel() if seconds==0.5 else None)
        self.assertFalse(job.run(daemon));self.assertEqual(daemon.commands,[("single","oneshot")])

    def test_manual_stop_releases_oneshot_without_advancing(self):
        job,daemon=self.setup_job(lambda seconds,j,d:d.override.update(state="stop"))
        self.assertFalse(job.run(daemon))
        self.assertEqual(daemon.commands,[("single","oneshot"),("single","0")])

    def test_external_seek_queue_change_or_pause_cancels(self):
        for change in ({"elapsed":"0"},{"playlist":"8"},{"state":"pause"}):
            with self.subTest(change=change):
                job,daemon=self.setup_job(lambda seconds,j,d:d.override.update(change))
                self.assertFalse(job.run(daemon))
                self.assertEqual(daemon.commands[-1],("single","0"))
                self.assertFalse(any(c[0]=="pause" for c in daemon.commands))

    def test_changed_next_or_seek_during_gap_never_resumes(self):
        for change in ({"songid":"3"},{"elapsed":"0.2"},{"playlist":"8"},{"state":"play"}):
            with self.subTest(change=change):
                job,daemon=self.setup_job(lambda seconds,j,d:d.override.update(change) if seconds==0.5 else None)
                self.assertFalse(job.run(daemon))
                self.assertFalse(any(c[0]=="pause" for c in daemon.commands))

    def test_repeat_random_consume_and_user_single_are_never_borrowed(self):
        for change in ({"repeat":"1"},{"random":"1"},{"consume":"1"},{"single":"1"}):
            with self.subTest(change=change):
                job,daemon=self.setup_job();daemon.override.update(change)
                self.assertFalse(job.run(daemon));self.assertEqual(daemon.commands,[])

    def test_external_repeat_one_is_not_cleared_by_cleanup(self):
        job,daemon=self.setup_job(lambda seconds,j,d:d.override.update(single="1"))
        self.assertFalse(job.run(daemon))
        self.assertEqual(daemon.commands,[("single","oneshot")])

    def test_legacy_automix_cannot_override_straight_album_default(self):
        b=SimpleNamespace(_queue=[{"file":"a"},{"file":"b"}],_queue_pos=0,
            _defined_queue_active=True,_defined_queue_kind="album",
            _defined_queue_files=("a","b"),_context_shuffle_mode="off",
            _xfade_base=6,_automix_on=True,_mix_style="blend",_dj_active=False)
        self.assertEqual(Backend._transition_target(b),(None,0))
        b._mix_style="fade"
        self.assertEqual(Backend._transition_target(b),(None,0))
        b._album_crossfade_enabled=True
        self.assertEqual(Backend._transition_target(b),(None,6))
        b._context_shuffle_mode="standard";b._mix_style="blend"
        self.assertEqual(Backend._transition_target(b),(1.5,6))
        self.assertEqual(b._xfade_base,6)

    def test_all_public_transport_paths_cancel_gap_including_noop_pause(self):
        for method,args in (("pause",()),("play",()),("stop",()),
                            ("playPause",()),("seek",(12,)),
                            ("_on_transport_requested",("pause",))):
            with self.subTest(method=method):
                job=GapPauseJob(1,2)
                b=SimpleNamespace(_gap_pause_job=job,_state="pause",_duration=30,
                    _transport_intent_target=None,_playback_intent_active=set())
                calls=[]
                b._start_playback_intent=lambda key,request:calls.append((key,request)) or True
                b._request_playback_intent=lambda key,request:Backend._request_playback_intent(b,key,request)
                b.requestTransport=lambda value:Backend.requestTransport(b,value)
                b.requestPlayPause=lambda:Backend.requestPlayPause(b)
                b.requestSeek=lambda value:Backend.requestSeek(b,value)
                b._seek_current_once=lambda value:Backend._seek_current_once(b,value)
                getattr(Backend,method)(b,*args)
                self.assertTrue(job.cancelled.is_set())
                self.assertEqual(len(calls),1)

    def test_worker_releases_oneshot_before_executing_transport(self):
        events=[]
        b=SimpleNamespace(_gap_pause_job=SimpleNamespace(
            cancel_and_wait=lambda:events.append("released")),_workers=None,
            _playbackIntentReady=SimpleNamespace(emit=lambda payload:events.append("published")))
        @contextlib.contextmanager
        def client(*args,**kwargs):
            events.append("connected");yield object()
        controller=SimpleNamespace(set_state=lambda state:events.append(state))
        with patch("ampere.mpdclient.temporary_mpd_client",client),patch(
                "ampere.mpdclient.PlaybackController",return_value=controller):
            Backend._run_playback_intent(b,"transport",{"state":"pause"})
        self.assertEqual(events,["released","connected","pause","published"])

    def test_album_ownership_waits_for_full_legacy_blend_restore(self):
        b=SimpleNamespace(_gap_pause_job=None,_state="play",_dj_on=False,
            _dj_active=False,_album_transition_owned=True,_automix_on=True,
            _mix_style="blend",_xfade_base=4,_xfade=4,
            _daemon_mixramp_delay_on=False,_transition_settings_busy=True)
        Backend._reconcile_album_playback(b)
        self.assertTrue(b._album_transition_owned)
        calls=[];b._transition_settings_busy=False
        b._request_internal_transition=lambda **kw:calls.append(kw)
        Backend._reconcile_album_playback(b)
        self.assertTrue(b._album_transition_owned)
        self.assertEqual(calls,[{"mixramp_delay":1.5,"crossfade":4}])
        b._daemon_mixramp_delay_on=True
        Backend._reconcile_album_playback(b)
        self.assertFalse(b._album_transition_owned)

    def test_background_refill_cannot_cancel_gap_before_eof_heartbeat_arrives(self):
        b=SimpleNamespace(_gap_pause_job=GapPauseJob(1,2),_state="play",
                          _queue_pos=0,_repeat=False,_dj_on=False,
                          _mix_busy=True)
        # GUI play state is deliberately stale while MPD is already EOF-paused.
        self.assertTrue(Backend._refill_blocked(b))
        Backend._maybe_mix_extend(b)  # must not launch analysis
        Backend._on_mix_maps(b,{})  # must not publish a ready reorder
        self.assertFalse(b._mix_busy)
        b._gap_pause_job=None
        self.assertFalse(Backend._refill_blocked(b))

    def test_gap_arming_yields_to_already_started_background_planners(self):
        for owner in ("_radio_busy", "_mix_busy", "_smart_refill_busy"):
            with self.subTest(owner=owner):
                b=SimpleNamespace(_gap_pause_job=None,_state="play",_dj_on=False,
                    _dj_active=False,_album_transition_owned=False,_automix_on=False,
                    _mix_style="blend",_xfade_base=0,_xfade=0,
                    _gapless_enabled=False,_transition_settings_busy=False,
                    _repeat=False,_single=False,_random=False,
                    _playback_intent_active=set(),
                    _queue_mutations=SimpleNamespace(active_owner=None),
                    _queue=[{"file":"a","id":1},{"file":"b","id":2}],
                    _queue_pos=0,_cur_songid=1)
                setattr(b,owner,True)
                jobs=[]
                b._start_worker=lambda *args,**kwargs:jobs.append(args) or True
                Backend._reconcile_album_playback(b)
                self.assertIsNone(b._gap_pause_job)
                self.assertEqual(jobs,[])
                # The same boundary can arm once the planner publishes and
                # releases ownership; no attempted-boundary marker was consumed.
                setattr(b,owner,False)
                Backend._reconcile_album_playback(b)
                self.assertIsInstance(b._gap_pause_job,GapPauseJob)
                self.assertEqual(len(jobs),1)


if __name__ == "__main__": unittest.main()
