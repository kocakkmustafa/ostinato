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


if __name__ == "__main__":
    unittest.main()
