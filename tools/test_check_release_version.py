"""check_release_version: build KESİN büyük, çift benzersiz, mağaza son build'i, aday = geri okuma ZORUNLU (OST-010, H-8)."""

import contextlib
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

import check_release_version as crv

PUB = "name: x\nversion: {v}\nenvironment:\n  sdk: ^3.0.0\n"


def rel(ref, version, build):
    return {"ref": ref, "version": version, "build": build}


class DecisionTest(unittest.TestCase):
    R = [rel("origin/release/1.0.2", "1.0.2", 11), rel("origin/release/1.0.3", "1.0.3", 12)]

    def test_higher_build_than_every_release_is_green(self):
        self.assertEqual(crv.violations("2.0.0", 13, self.R), [])

    def test_equal_build_is_red(self):
        out = crv.violations("2.0.0", 12, self.R)
        self.assertTrue(out and "KESİN büyük" in out[0], out)

    def test_lower_build_is_red_and_names_the_branch(self):
        out = crv.violations("1.0.1", 10, self.R)
        self.assertTrue(any("release/1.0.3" in o for o in out), out)

    def test_same_version_and_build_pair_is_red(self):
        out = crv.violations("1.0.3", 12, self.R)
        self.assertTrue(any("çifti" in o for o in out), out)

    def test_same_version_new_build_is_green(self):
        self.assertEqual(crv.violations("1.0.3", 13, self.R), [])

    def test_no_release_branches_is_green(self):
        self.assertEqual(crv.violations("1.0.0", 1, []), [])

    def test_store_last_build_must_be_strictly_lower(self):
        store = {"ios": [11, 13], "android": [12]}
        out = crv.violations("2.0.0", 13, self.R, store)
        self.assertTrue(any("ios son build 13" in o for o in out), out)
        self.assertEqual(crv.violations("2.0.0", 14, self.R, store), [])

    def test_store_android_is_checked_too(self):
        out = crv.violations("2.0.0", 13, self.R, {"ios": [], "android": [20]})
        self.assertTrue(any("android son build 20" in o for o in out), out)

    def test_candidate_requires_store_readback(self):
        out = crv.violations("2.0.0", 13, self.R, None, candidate=True)
        self.assertTrue(any("geri okuma kanıtı yok" in o for o in out), out)

    def test_candidate_requires_both_stores_to_report_builds(self):
        out = crv.violations("2.0.0", 13, self.R, {"ios": [5], "android": []}, candidate=True)
        self.assertTrue(any("android için build içermiyor" in o for o in out), out)

    def test_non_candidate_without_store_is_green(self):
        self.assertEqual(crv.violations("2.0.0", 13, self.R, None), [])


class ParsingTest(unittest.TestCase):
    def test_version_and_build_are_read(self):
        self.assertEqual(crv.parse_version(PUB.format(v="2.0.0+13")), ("2.0.0", 13))

    def test_a_missing_or_malformed_line_is_unreadable(self):
        for text in ("name: x\n", PUB.format(v="2.0.0"), PUB.format(v="2.0+13"), PUB.format(v="abc")):
            with self.assertRaises(crv.Unreadable):
                crv.parse_version(text)


class CliTest(unittest.TestCase):
    def run_cli(self, pubspec, releases=None, store=None, extra=()):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        r = Path(tmp.name)
        if pubspec is not None:
            (r / "pubspec.yaml").write_text(pubspec, encoding="utf-8")
        args = ["check_release_version.py", "--root", str(r), *extra]
        if releases is not None:
            (r / "rel.json").write_text(json.dumps(releases), encoding="utf-8")
            args += ["--release-versions", str(r / "rel.json")]
        if store is not None:
            (r / "store.json").write_text(store if isinstance(store, str) else json.dumps(store), encoding="utf-8")
            args += ["--store-builds", str(r / "store.json")]
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = crv.main(args)
        return code, buf.getvalue()

    REL = [{"ref": "origin/release/1.0.3", "version": "1.0.3+12"}]

    def test_green_and_red_exit_codes(self):
        code, out = self.run_cli(PUB.format(v="2.0.0+13"), self.REL)
        self.assertEqual(code, 0, out)
        self.assertIn("TEMİZ", out)
        code, out = self.run_cli(PUB.format(v="1.0.1+10"), self.REL)
        self.assertEqual(code, 1, out)
        self.assertIn("KIRMIZI", out)

    def test_missing_pubspec_or_bad_json_is_2_not_green(self):
        self.assertEqual(self.run_cli(None, self.REL)[0], 2)
        self.assertEqual(self.run_cli(PUB.format(v="2.0.0+13"), self.REL, store="{bozuk")[0], 2)
        self.assertEqual(self.run_cli(PUB.format(v="2.0.0+13"), self.REL, store={"ios": ["x"]})[0], 2)

    def test_candidate_without_store_is_red(self):
        code, out = self.run_cli(PUB.format(v="2.0.0+13"), self.REL, extra=("--release-candidate",))
        self.assertEqual(code, 1, out)

    def test_store_json_makes_the_gate_stricter(self):
        code, out = self.run_cli(PUB.format(v="2.0.0+13"), self.REL, store={"ios": [13], "android": [9]})
        self.assertEqual(code, 1, out)
        code, out = self.run_cli(PUB.format(v="2.0.0+14"), self.REL, store={"ios": [13], "android": [9]},
                                 extra=("--release-candidate",))
        self.assertEqual(code, 0, out)


class GitReleaseBranchesTest(unittest.TestCase):
    """Gerçek git deposunda `release/*` dallarından build okuma (sürüm dalının kendisi hariç)."""

    def git(self, root, *args):
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        subprocess.run(["git", "-C", str(root), "-c", "user.email=t@example.invalid", "-c", "user.name=t", *args],
                       check=True, capture_output=True, env=env)

    def repo(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        r = Path(tmp.name)
        self.git(r, "init", "-q", "-b", "main")
        (r / "pubspec.yaml").write_text(PUB.format(v="1.0.1+10"), encoding="utf-8")
        self.git(r, "add", "--", "pubspec.yaml")
        self.git(r, "commit", "-q", "-m", "baz")
        self.git(r, "checkout", "-q", "-b", "release/1.0.3")
        (r / "pubspec.yaml").write_text(PUB.format(v="1.0.3+12"), encoding="utf-8")
        self.git(r, "commit", "-q", "-am", "rel")
        self.git(r, "checkout", "-q", "main")
        return r

    def test_main_is_red_against_the_release_branch_and_green_after_the_bump(self):
        r = self.repo()
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(crv.main(["x", "--root", str(r)]), 1)
        self.assertIn("release/1.0.3", buf.getvalue())
        (r / "pubspec.yaml").write_text(PUB.format(v="2.0.0+13"), encoding="utf-8")
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(crv.main(["x", "--root", str(r)]), 0, buf.getvalue())

    def test_a_release_branch_is_not_checked_against_itself(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "release/1.0.3")
        self.assertEqual([x["ref"] for x in crv.release_versions_from_git(r)], [])

    def test_no_git_repo_is_unreadable(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "pubspec.yaml").write_text(PUB.format(v="2.0.0+13"), encoding="utf-8")
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                self.assertEqual(crv.main(["x", "--root", d]), 2)


if __name__ == "__main__":
    unittest.main()
