"""Duruş kapılarının sentetik fikstürü (OST-117, H-9): kapılar yeşil VE sabotajda kırmızı.

Altı kapının mantığı gerçek eğitmen verisi olmadan sınanır; "hep yeşil" bir kapı sınanmış
sayılmaz, bu yüzden her kapı için bilinen bir sabotaj kırmızı vermek zorundadır.
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent

sys.path.insert(0, str(TOOLS))
os.environ["OSTINATO_HARVEST"] = "synthetic"
import harvest_source as hs  # noqa: E402
import replay_check  # noqa: E402


def run_gate(script, *args, sabotage=None):
    env = dict(os.environ, OSTINATO_HARVEST="synthetic", PYTHONDONTWRITEBYTECODE="1")
    env.pop("OSTINATO_SYNTH_SABOTAGE", None)
    if sabotage:
        env["OSTINATO_SYNTH_SABOTAGE"] = sabotage
    p = subprocess.run([sys.executable, str(TOOLS / script), *args], cwd=ROOT, env=env,
                       capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


class SyntheticFixtureShape(unittest.TestCase):
    def test_layout_matches_the_real_archive_and_is_deterministic(self):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            hs.build(a)
            hs.build(b)
            for inst in hs.INSTRUMENTS:
                m = json.loads((Path(a) / f"hold-windows-{inst}.json").read_text())
                self.assertTrue(all("tStartS" in r and "tEndS" in r for r in m["sources"]))
                for r in m["sources"]:
                    fa = (Path(a) / "landmarks" / f"{r['videoId']}.full.json").read_text()
                    fb = (Path(b) / "landmarks" / f"{r['videoId']}.full.json").read_text()
                    self.assertEqual(fa, fb, "aynı tohum aynı baytları vermeli")

    def test_trunk_tilt_matches_the_requested_angle(self):
        import random
        rng = random.Random(1)
        for deg in (0.5, 7.0, 14.0, 33.3):
            w = hs.pose(rng, deg)
            self.assertAlmostEqual(replay_check.POSE["trunk_tilt"](w), deg, places=2)

    def test_all_pose_metrics_are_finite_numbers(self):
        import math
        import random
        rng = random.Random(2)
        w = hs.pose(rng, 10.0)
        for name, fn in replay_check.POSE.items():
            self.assertTrue(math.isfinite(fn(w)), name)

    def test_no_real_identity_or_footage_in_the_data(self):
        with tempfile.TemporaryDirectory() as d:
            hs.build(d)
            for p in Path(d).rglob("*.json"):
                doc = json.loads(p.read_text())
                self.assertEqual(set(doc), {"frames"} if "landmarks" in p.parts else {"sources"})


class GatesAreGreenOnSyntheticData(unittest.TestCase):
    def test_every_harvest_gate_passes(self):
        for script, args in (("validate_observation_cues.py", ()),
                             ("gen_posture_contract.py", ("--check",)),
                             ("positive_twin_audit.py", ()),
                             ("verify_end_to_end_session.py", ()),
                             ("fixture_check.py", ()),
                             ("replay_check.py", ())):
            rc, out = run_gate(script, *args)
            self.assertEqual(rc, 0, f"{script}\n{out[-1500:]}")
            self.assertIn("SENTETİK", out, f"{script} kipini yazmalı")


class GatesTurnRedOnKnownSabotage(unittest.TestCase):
    def test_hold_window_over_threshold_fails_observation_cue_gate(self):
        rc, out = run_gate("validate_observation_cues.py", sabotage="hold_over_threshold")
        self.assertEqual(rc, 1, out[-800:])
        self.assertIn("ŞART 6b", out)

    def test_cue_that_never_fires_fails_observation_cue_gate(self):
        rc, out = run_gate("validate_observation_cues.py", sabotage="never_over_threshold")
        self.assertEqual(rc, 1, out[-800:])
        self.assertIn("HİÇBİRİNDE", out)

    def test_missing_hold_windows_fail_observation_cue_gate(self):
        rc, out = run_gate("validate_observation_cues.py", sabotage="no_hold_windows")
        self.assertEqual(rc, 1, out[-800:])

    def test_positive_twin_without_a_speaking_twin_is_red(self):
        rc, out = run_gate("positive_twin_audit.py", sabotage="never_over_threshold")
        self.assertEqual(rc, 1, out[-800:])
        self.assertIn("İKİZ YOK", out)

    def test_end_to_end_chain_without_hold_windows_is_red(self):
        rc, out = run_gate("verify_end_to_end_session.py", sabotage="no_hold_windows")
        self.assertNotEqual(rc, 0)
        self.assertIn("hold-penceresi olan ATTESTED take YOK", out)

    def test_fixture_inventory_with_no_frames_is_red(self):
        # Boş fikstür "0 live" ile sessizce geçmemeli (gözden geçirme bulgusu).
        rc, out = run_gate("fixture_check.py", sabotage="empty_frames")
        self.assertNotEqual(rc, 0, out[-800:])

    def test_replay_with_no_frames_is_red(self):
        rc, out = run_gate("replay_check.py", sabotage="empty_frames")
        self.assertNotEqual(rc, 0, out[-800:])
        self.assertIn("HİÇ ATEŞLENMEDİ", out)

    def test_contract_builder_logic_catches_a_wrong_band(self):
        # Üretici sabotajı: bir take'in hold-penceresi eğimi kayınca bant beklenenle uyuşmaz.
        rc, out = run_gate("gen_posture_contract.py", "--check", sabotage="shifted_band")
        self.assertEqual(rc, 1, out[-800:])


class ContractCheckIsNotVacuousInSyntheticMode(unittest.TestCase):
    def test_stale_repo_derived_field_is_caught(self):
        import gen_posture_contract as g
        built = g.build()
        cur = json.loads(json.dumps(built))
        self.assertEqual(g.check_synthetic(built, cur), [])
        cur["guitar"]["teacherCount"] += 1
        self.assertTrue(any("teacherCount" in p for p in g.check_synthetic(built, cur)))

    def test_broken_committed_band_is_caught(self):
        import gen_posture_contract as g
        built = g.build()
        cur = json.loads(json.dumps(built))
        cur["voice"]["bandHighDeg"] = cur["voice"]["cueThresholdDeg"] + 5
        self.assertTrue(any("yapısal olarak bozuk" in p for p in g.check_synthetic(built, cur)))
        cur = json.loads(json.dumps(built))
        cur["piano"]["bandLowDeg"], cur["piano"]["bandHighDeg"] = 9.0, 3.0
        self.assertTrue(any("yapısal olarak bozuk" in p for p in g.check_synthetic(built, cur)))


if __name__ == "__main__":
    unittest.main()
