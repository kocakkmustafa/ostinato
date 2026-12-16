#!/usr/bin/env python3
"""tools/gen_out_of_scope.py öz-testi (YENİ-53). Betik GEÇİCİ kopya üzerinde koşar; depoya dokunmaz."""
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "tools" / "gen_out_of_scope.py"
LIB = "assets/content/library.json"
TAX = "config/error-taxonomy.w1.json"


def run(cwd, *args):
    return subprocess.run([sys.executable, "-B", str(SCRIPT), *args],
                          cwd=cwd, capture_output=True, text=True)


class GenOutOfScopeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)
        for rel in (LIB, TAX):
            (self.dir / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / rel, self.dir / rel)

    def test_write_mode_does_not_emit_coming_soon(self):
        r = run(self.dir)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        text = (self.dir / LIB).read_text(encoding="utf-8")
        self.assertNotIn("comingSoon", text)
        self.assertNotIn("comingSoon", r.stdout)

    def test_write_mode_is_idempotent_on_clean_library(self):
        run(self.dir)
        self.assertEqual((self.dir / LIB).read_text(encoding="utf-8"),
                         (ROOT / LIB).read_text(encoding="utf-8"))

    def test_check_passes_on_clean_repo(self):
        r = run(ROOT, "--check")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
