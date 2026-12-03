"""OST-130: `gen_expert_inventory.py --check` kontrol kipi — kancada/kapıda YAZMA 0, `git status` temiz.

Kaynak vaka (DEN-KT-33): kapı olarak koşan üretici her koşuda izlenen
`docs/g1/uzman-turu-envanteri.json`ı YENİDEN YAZIYORDU (bayt aynı olsa bile mtime/ağaç kirlenir,
içerik farklıysa commit'e karışmamış değişiklik doğurur). Kapı OKUR ve KARŞILAŞTIRIR; yazma yalnız
`tools/gen_expert_inventory.py` (bayraksız) ile, elle.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
TOOL = REPO / "tools" / "gen_expert_inventory.py"
DEST = Path("docs/g1/uzman-turu-envanteri.json")


def run_tool(cwd, *args):
    return subprocess.run([sys.executable, "-B", str(TOOL), *args], cwd=cwd, capture_output=True, text=True)


class ExpertInventoryCheckModeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        shutil.copytree(REPO / "config" / "rulesets", self.tmp / "config" / "rulesets")
        (self.tmp / DEST).parent.mkdir(parents=True)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _generate(self):
        r = run_tool(self.tmp)
        self.assertEqual(r.returncode, 0, r.stderr)
        return self.tmp / DEST

    def test_default_mode_still_writes_the_inventory(self):
        self.assertFalse((self.tmp / DEST).exists())
        self.assertTrue(self._generate().is_file())

    def test_check_on_fresh_inventory_is_green_and_writes_nothing(self):
        dest = self._generate()
        before = (dest.read_bytes(), dest.stat().st_mtime_ns)
        os.utime(dest, ns=(1, 1))  # mtime'ı eskit: yeniden yazılırsa değişir
        mtime = dest.stat().st_mtime_ns
        r = run_tool(self.tmp, "--check")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(dest.read_bytes(), before[0])
        self.assertEqual(dest.stat().st_mtime_ns, mtime, "--check dosyaya YAZDI (mtime değişti)")

    def test_check_on_stale_inventory_is_red_and_does_not_fix_it(self):
        dest = self._generate()
        stale = dest.read_bytes().replace(b'"settledCount"', b'"settledCountX"')
        dest.write_bytes(stale)
        r = run_tool(self.tmp, "--check")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertEqual(dest.read_bytes(), stale, "--check bayat dosyayı sessizce DÜZELTTİ")
        self.assertIn("gen_expert_inventory.py", r.stdout + r.stderr)  # nasıl yenileneceği yazılı

    def test_check_with_missing_inventory_is_red_and_creates_nothing(self):
        r = run_tool(self.tmp, "--check")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertFalse((self.tmp / DEST).exists())

    def test_gate_in_run_gates_uses_check_mode(self):
        gates = (REPO / "tools" / "run_gates.sh").read_text(encoding="utf-8")
        line = [l for l in gates.splitlines() if l.startswith('run "uzman-bekleyen envanteri"')]
        self.assertEqual(len(line), 1, line)
        self.assertIn("gen_expert_inventory.py --check", line[0])

    def test_real_tree_check_is_green_and_leaves_git_status_clean(self):
        dest = REPO / DEST
        before = (dest.read_bytes(), dest.stat().st_mtime_ns)
        r = run_tool(REPO, "--check")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual((dest.read_bytes(), dest.stat().st_mtime_ns), before)
        st = subprocess.run(["git", "status", "--porcelain", "--", str(DEST)], cwd=REPO,
                            capture_output=True, text=True).stdout
        self.assertEqual(st.strip(), "", "uzman envanteri git'te kirli: " + st)


if __name__ == "__main__":
    unittest.main()
