"""Filter selection exercises production control payloads without live audio."""
import copy
import math
from pathlib import Path
import re
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

from ampere.peq import (CHAIN_NODES, CORRECTION_SLOTS, EqManager,
                        _chain_conf_text, _coeffs, _mag_db, default_bands,
                        default_profile)


def manager():
    m = SimpleNamespace(
        _bands=default_bands(), _profile=default_profile(), _enabled=False,
        _dirty=False, _preamp=-3.0, _tone={"bass": 2, "treble": -1, "balance": .2},
        _node_id=123, _sink="test", _editing="Default", _auto_genre=False,
        _last_file="", _profile_source_path=None, _profile_corrupt_text=None,
        _profile_read_error="", _persistence_failed=False,
        changed=Mock(), errorOccurred=Mock(), _schedule_push=Mock(),
        _report_runtime_failure=Mock(), _mark_runtime_recovered=Mock())
    return m


def payload(m):
    with patch("ampere.peq.subprocess.run", return_value=SimpleNamespace(returncode=0)) as run:
        EqManager._push_now(m)
    args = run.call_args.args[0]
    assert args[:4] == ["pw-cli", "set-param", "123", "Props"]
    params = dict((key, float(value)) for key, value in
                  re.findall(r'"([^"]+)" (-?[\d.]+)', args[4]))
    return params, args[4]


class BandTypeTests(unittest.TestCase):
    def test_types_and_aliases_preserve_all_other_fields_and_order(self):
        for index in (0, 4, 9):
            for supplied, expected in (("PK", "PK"), ("LSQ", "LS"),
                                       ("HSQ", "HS"), ("LS", "LS"), ("HS", "HS")):
                with self.subTest(index=index, supplied=supplied):
                    m = manager()
                    m._bands[index]["type"] = "HS" if expected != "HS" else "LS"
                    before = copy.deepcopy(m._bands)
                    EqManager.setBandType(m, index, supplied)
                    before[index]["type"] = expected
                    self.assertEqual(m._bands, before)
                    self.assertTrue(m._dirty)
                    self.assertTrue(m._enabled)
                    m.changed.emit.assert_called_once_with()
                    m._schedule_push.assert_called_once_with()

    def test_invalid_or_unchanged_selection_is_noop(self):
        for index, typ in ((-1, "PK"), (10, "PK"), ("1", "PK"), (0, "LP"),
                           (0, ""), (0, None), (0, []), (0, "LSQ")):
            m = manager()
            before = copy.deepcopy(m._bands)
            EqManager.setBandType(m, index, typ)
            self.assertEqual(before, m._bands)
            self.assertFalse(m._dirty)
            m._schedule_push.assert_not_called()

    def test_graph_connects_every_filter_and_keeps_legacy_node_names(self):
        conf = _chain_conf_text()
        self.assertEqual(len(CHAIN_NODES), 50)
        self.assertEqual(len({n for n, _, _ in CHAIN_NODES}), 50)
        self.assertIn('inputs  = [ "ls:In" ]', conf)
        for previous, current in zip(CHAIN_NODES, CHAIN_NODES[1:]):
            self.assertIn(f'output = "{previous[0]}:Out" input = "{current[0]}:In"', conf)
        for slot, typ, _ in CORRECTION_SLOTS:
            self.assertIn((slot, typ), [(n, t) for n, t, _ in CHAIN_NODES])

    def test_every_slot_uses_selected_type_and_resets_alternatives(self):
        m = manager()
        m._bands = [dict(node=slot, type="PK", freq=321.0, q=2.5, gain=6.0)
                    for slot, _, _ in CORRECTION_SLOTS]
        m._enabled = True
        for typ, suffix in (("PK", "pk"), ("LS", "ls"), ("HS", "hs")):
            for b in m._bands:
                b["type"] = typ
            params, _ = payload(m)
            for slot, default, _ in CORRECTION_SLOTS:
                active = slot if default == typ else f"{slot}_{suffix}"
                for node, node_type, _ in CHAIN_NODES[:-2]:
                    if node == slot or node.startswith(slot + "_"):
                        self.assertEqual(params[node + ":Gain"], 6 if node == active else 0)
                self.assertEqual(params[active + ":Freq"], 321)
                self.assertEqual(params[active + ":Q"], 2.5)
            self.assertEqual(params["tls:Gain"], 2)
            self.assertEqual(params["ths:Gain"], -1)

    def test_removed_slots_and_bypass_zero_all_filters_and_volume(self):
        m = manager()
        m._enabled = True
        m._bands[2].update(type="LS", gain=5)
        EqManager.removeBand(m, 2)
        params, _ = payload(m)
        self.assertTrue(all(params[n + ":Gain"] == 0 for n, _, _ in CHAIN_NODES[:-2]))
        m._bands[0]["gain"] = 5
        m._enabled = False
        params, raw = payload(m)
        self.assertTrue(all(params[n + ":Gain"] == 0 for n, _, _ in CHAIN_NODES))
        self.assertIn("channelVolumes = [ 1.000000 1.000000 ]", raw)

    def test_save_and_load_roundtrip_preserves_selected_types_and_values(self):
        with TemporaryDirectory() as directory:
            path = Path(directory) / "profile.json"
            m = manager()
            m._profile_path = lambda: path
            m._persist_json = lambda p, v: EqManager._persist_json(m, p, v)
            for i, typ in ((0, "PK"), (2, "HSQ"), (3, "LSQ"), (9, "LSQ")):
                EqManager.setBandType(m, i, typ)
            expected = copy.deepcopy(m._bands)
            EqManager.saveProfile(m)
            m._bands = []
            EqManager._load_profile(m)
            self.assertEqual(m._bands, expected)
            self.assertFalse(m._dirty)

    def test_curve_matches_selected_filter_parameters(self):
        m = manager()
        m._preamp = 0
        m._tone = dict(bass=0, treble=0, balance=0)
        for index in (0, 3, 9):
            for typ in ("PK", "LS", "HS"):
                m._bands = default_bands()
                m._bands[index].update(type=typ, freq=1000, q=1.8, gain=6)
                curve = EqManager.responseCurve(m, 31)
                b, a = _coeffs(typ, 1000, 1.8, 6)
                for i, db in enumerate(curve):
                    freq = 10 ** (math.log10(20) + 3 * i / 30)
                    self.assertAlmostEqual(db, _mag_db(b, a, freq), places=8)
                # Shelves with Q retain half their gain at the corner frequency.
                self.assertAlmostEqual(_mag_db(b, a, 1000), 6 if typ == "PK" else 3, places=8)

    def test_shelf_alias_coefficients_use_the_same_q_math(self):
        for alias, canonical in (("LSQ", "LS"), ("HSQ", "HS")):
            self.assertEqual(_coeffs(alias, 1000, 2, 6),
                             _coeffs(canonical, 1000, 2, 6))


if __name__ == "__main__":
    unittest.main()
