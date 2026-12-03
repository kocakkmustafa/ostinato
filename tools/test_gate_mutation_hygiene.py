"""MUT-A hijyeni (OST-143): izlenen varlığa yazan süreç dosyayı kirli bırakmaz.

Kaynak vaka: `jdump` `json.dumps` sonuna "\\n" koymuyordu → MUT-A, izlenen
`assets/content/library.json`u "No newline at end of file" ile bırakıyordu (wt-ost-117).
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import gate_mutation_test as gm  # noqa: E402

REPO = Path(__file__).resolve().parent.parent


def _git(cwd, *args):
    subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True)


class GateMutationHygieneTest(unittest.TestCase):
    def setUp(self):
        self._cwd = os.getcwd()
        self.tmp = Path(tempfile.mkdtemp())
        (self.tmp / "assets/content").mkdir(parents=True)
        shutil.copy(REPO / gm.LIBRARY, self.tmp / gm.LIBRARY)
        _git(self.tmp, "init", "-q")
        _git(self.tmp, "-c", "user.email=t@example.invalid", "-c", "user.name=t",
             "add", "--", gm.LIBRARY)
        _git(self.tmp, "-c", "user.email=t@example.invalid", "-c", "user.name=t",
             "commit", "-q", "-m", "baz", "--", gm.LIBRARY)
        os.chdir(self.tmp)

    def tearDown(self):
        os.chdir(self._cwd)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_jdump_roundtrip_of_tracked_library_leaves_git_diff_clean(self):
        # Serileştirme gidiş-dönüşü baytı DEĞİŞTİRMEMELİ: eksik "\n" tam burada kirletiyordu.
        before = gm._git_fingerprint([gm.LIBRARY])
        gm.jdump(gm.LIBRARY, gm.jload(gm.LIBRARY))
        self.assertEqual(gm._git_fingerprint([gm.LIBRARY]), before)
        self.assertTrue(Path(gm.LIBRARY).read_bytes().endswith(b"\n"))

    def test_git_fingerprint_detects_a_dirtied_tracked_file(self):
        # Sabotaj: izlenen dosya değişti → parmak izi farklı (kapı kırmızı yanar).
        before = gm._git_fingerprint([gm.LIBRARY])
        p = Path(gm.LIBRARY)
        p.write_bytes(p.read_bytes() + b" ")
        self.assertNotEqual(gm._git_fingerprint([gm.LIBRARY]), before)

    def test_git_fingerprint_is_stable_when_nothing_changed(self):
        self.assertEqual(gm._git_fingerprint([gm.LIBRARY]), gm._git_fingerprint([gm.LIBRARY]))

    def test_every_library_mutation_that_goes_through_jdump_ends_with_newline(self):
        for mut in (gm.m_locked_reason_junk, gm.m_not_measured_junk, gm.m_honesty_claim_lie,
                    gm.m_cue_in_locked_lesson, gm.m_error_code_as_cue):
            shutil.copy(REPO / gm.LIBRARY, gm.LIBRARY)
            mut(None)
            self.assertTrue(Path(gm.LIBRARY).read_bytes().endswith(b"\n"), mut.__name__)


class MutAWorksOnACopyTest(unittest.TestCase):
    """OST-130 (DEN-KT-36): MUT-A mutasyonları GERÇEK ağaca değil bir KOPYAYA uygular.

    Eski davranış: izlenen config/library/plist dosyaları yerinde değiştirilir, `finally` ile geri
    alınırdı; süreç öldürülürse (zaman aşımı, program güncellemesi) ağaç BOZUK kalırdı."""

    def setUp(self):
        self._cwd = os.getcwd()
        self._saved = (gm.GATES, gm.MUTATIONS, gm.LOG_PATH)
        self.real = Path(tempfile.mkdtemp())
        for rel in gm.TOUCHED:
            (self.real / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(REPO / rel, self.real / rel)
        (self.real / "marker.txt").write_text("gerçek ağaç\n", encoding="utf-8")
        # Gerçek depodaki .gitignore gibi: MUT-A'nın kendi günlük/yedek dosyaları izlenmez.
        (self.real / ".gitignore").write_text(".mutA-log*.jsonl\n.mutA-backup/\n", encoding="utf-8")
        _git(self.real, "init", "-q")
        ident = ["-c", "user.email=t@example.invalid", "-c", "user.name=t"]
        _git(self.real, *ident, "add", "--", ".")
        _git(self.real, *ident, "commit", "-q", "-m", "baz")
        gm.GATES = {"yeşil": [sys.executable, "-c", "pass"]}
        os.chdir(self.real)

    def tearDown(self):
        os.chdir(self._cwd)
        gm.GATES, gm.MUTATIONS, gm.LOG_PATH = self._saved
        shutil.rmtree(self.real, ignore_errors=True)

    def _status(self):
        return subprocess.run(["git", "status", "--porcelain"], cwd=self.real, capture_output=True,
                              text=True).stdout

    def test_mutation_runs_in_a_copy_and_real_tree_is_untouched(self):
        seen = {}

        def probe(_):
            seen["cwd"] = Path.cwd().resolve()
            seen["real_before_mutation"] = (self.real / gm.LIBRARY).read_bytes()
            gm.jdump(gm.LIBRARY, {"mutated": True})  # kopyada (cwd) yazar
            seen["real_after_mutation"] = (self.real / gm.LIBRARY).read_bytes()
            seen["copy_text"] = Path(gm.LIBRARY).read_text(encoding="utf-8")

        gm.MUTATIONS = [("probe", "control", probe, [])]
        with unittest.mock.patch("sys.stdout", new_callable=__import__("io").StringIO):
            rc = gm.main()
        self.assertEqual(rc, 0)
        self.assertNotEqual(seen["cwd"], self.real.resolve(), "mutasyon GERÇEK ağaçta (cwd=gerçek) uygulandı")
        self.assertIn('"mutated"', seen["copy_text"])
        self.assertEqual(seen["real_before_mutation"], seen["real_after_mutation"],
                         "mutasyon sırasında gerçek dosya DEĞİŞTİ")
        self.assertEqual(self._status(), "", "MUT-A sonrası gerçek ağaç kirli: " + self._status())
        self.assertFalse((self.real / ".mutA-backup").exists(), "yedek dizini gerçek ağaçta kaldı")
        self.assertEqual(Path.cwd().resolve(), self.real.resolve(), "koşum cwd'yi geri koymadı")

    def test_killed_mid_mutation_leaves_the_real_tree_clean(self):
        # Süreç mutasyonun ORTASINDA ölür (istisna `finally`yi atlatamayan bir öldürmenin yerine):
        # gerçek ağaçta hiçbir şey değişmemiş olmalı, "onarım" gerekmemeli.
        def dies(_):
            gm.jdump(gm.LIBRARY, {"half": "done"})
            raise KeyboardInterrupt()

        gm.MUTATIONS = [("dies", "control", dies, [])]
        with unittest.mock.patch("sys.stdout", new_callable=__import__("io").StringIO):
            with self.assertRaises(KeyboardInterrupt):
                gm.main()
        self.assertEqual(self._status(), "", "yarım kalan koşum gerçek ağacı bozdu: " + self._status())
        self.assertFalse((self.real / ".mutA-backup" / "IN-FLIGHT").exists())

    def test_persistent_log_is_written_to_the_real_tree(self):
        gm.MUTATIONS = [("noop", "control", lambda _: None, [])]
        with unittest.mock.patch("sys.stdout", new_callable=__import__("io").StringIO):
            self.assertEqual(gm.main(), 0)
        log = (self.real / ".mutA-log.jsonl").read_text(encoding="utf-8")
        self.assertIn('"run_end"', log)

    def test_report_states_the_gate_coverage_limit(self):
        # DEN-KT-36: "MUT-A yalnız 5 kapıyı kapsıyor" rapora yazılır, kapsam sınırı gizlenmez.
        gm.GATES = {f"kapı{i}": [sys.executable, "-c", "pass"] for i in range(5)}
        gm.MUTATIONS = [("noop", "control", lambda _: None, [])]
        buf = __import__("io").StringIO()
        with unittest.mock.patch("sys.stdout", buf):
            gm.main()
        out = buf.getvalue()
        self.assertIn("KAPSAM SINIRI", out)
        self.assertIn("yalnız 5 kapı", out)
        self.assertIn("sınanmaz", out)


if __name__ == "__main__":
    unittest.main()
