"""OST-130 (DEN-KT-33): commit kancaları — pre-commit hangi ağacı sınadığını söyler; commit-msg kişisel yolu keser.

pre-commit: kapılar ÇALIŞMA AĞACINI sınar (dizindekini değil). Kısmi hazırlamada (`git add -p`) sınanan
içerik ≠ commit'lenen içerik; kanca bunu sessiz geçmez, UYARIR (engellemez: `git commit -- <yol>` biçimi
zaten çalışma ağacını commit'ler).
commit-msg: herkese açık depoya yerel ev dizini/kullanıcı adı yazılmaz (Orchestration md.9); mesajda
unix ya da Windows ev dizini yolu varsa commit REDDEDİLİR. Sentetik yollar PARÇALARDAN kurulur
(tools/check_licenses.py yerel yol kapısı bu dosyayı da tarar; OST-182).
"""
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HOOKS = REPO / "tools" / "git-hooks"
IDENT = ["-c", "user.email=t@example.invalid", "-c", "user.name=t"]
_U, _H = "Us" + "ers", "ho" + "me"  # ev dizini kök adları: parçalı yazım (kapı kendini yakalamasın)


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)


class HooksTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        git(self.tmp, "init", "-q")
        (self.tmp / "tools").mkdir()
        # run_gates.sh yerine kancanın NEYİ çağırdığını kaydeden sahte
        (self.tmp / "tools" / "run_gates.sh").write_text('echo "GATES:$*"\n', encoding="utf-8")
        (self.tmp / "a.txt").write_text("bir\n", encoding="utf-8")
        git(self.tmp, "add", "--", "a.txt", "tools/run_gates.sh")
        git(self.tmp, *IDENT, "commit", "-q", "-m", "baz")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def pre_commit(self, **env):
        e = {**os.environ, **env}
        e.pop("SKIP_PRE_COMMIT_GATE", None) if "SKIP_PRE_COMMIT_GATE" not in env else None
        return subprocess.run(["bash", str(HOOKS / "pre-commit")], cwd=self.tmp, capture_output=True,
                              text=True, env=e)

    def commit_msg(self, text):
        f = self.tmp / "MSG"
        f.write_text(text, encoding="utf-8")
        return subprocess.run(["bash", str(HOOKS / "commit-msg"), str(f)], cwd=self.tmp,
                              capture_output=True, text=True)

    def test_pre_commit_runs_fast_set_and_is_silent_when_tree_equals_index(self):
        r = self.pre_commit()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("GATES:--set fast", r.stdout)
        self.assertNotIn("UYARI", r.stdout + r.stderr)

    def test_pre_commit_warns_when_worktree_differs_from_index(self):
        (self.tmp / "a.txt").write_text("iki\n", encoding="utf-8")
        git(self.tmp, "add", "--", "a.txt")
        (self.tmp / "a.txt").write_text("iki\nüç (hazırlanmadı)\n", encoding="utf-8")
        r = self.pre_commit()
        self.assertEqual(r.returncode, 0, "uyarı engel olmamalı: " + r.stdout + r.stderr)
        out = r.stdout + r.stderr
        self.assertIn("UYARI", out)
        self.assertIn("a.txt", out)
        self.assertIn("ÇALIŞMA AĞACI", out)

    def test_pre_commit_skip_switch_still_works(self):
        r = self.pre_commit(SKIP_PRE_COMMIT_GATE="1")
        self.assertEqual(r.returncode, 0)
        self.assertNotIn("GATES:", r.stdout)

    def test_commit_msg_rejects_local_home_paths(self):
        for bad in ("fix: /" + _U + "/biri/Developer/x içinden", "log /" + _H + "/biri/proje",
                    "C:\\" + _U + "\\biri\\x", "log /" + _U.upper() + "/biri/x", "log C:/" + _U + "/biri/x"):
            r = self.commit_msg(bad + "\n")
            self.assertEqual(r.returncode, 1, (bad, r.stdout, r.stderr))
            self.assertIn("kişisel", r.stdout + r.stderr)

    def test_commit_msg_accepts_normal_messages_and_trailers(self):
        msg = ("ci(OST-130): kanca hijyeni\n\nGövde: /tools/ ve ~/ gibi göreli yollar serbest.\n\n"
               "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>\n")
        r = self.commit_msg(msg)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_commit_msg_ignores_git_comment_lines(self):
        # git şablon yorumları (# ile) kişisel yol içerebilir; mesaj sayılmaz.
        r = self.commit_msg("ci: temiz mesaj\n# Please enter ... /" + _U + "/biri/x\n")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
