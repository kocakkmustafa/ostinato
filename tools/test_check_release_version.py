"""check_release_version: build KESİN büyük, çift benzersiz, mağaza son build'i, aday = geri okuma ZORUNLU (OST-010, H-8)."""

import contextlib
import datetime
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


class TightenedInputTest(unittest.TestCase):
    """OST-219 (1)(2)(3): bozuk/boş girdi yeşil sayılmaz (çıkış 2); build ≥ 1."""

    run_cli = CliTest.run_cli
    REL = CliTest.REL

    def test_store_value_as_plain_text_is_not_read_char_by_char(self):
        # {"ios": "99"}: eskiden "9","9" okunup en yüksek build 9 sayılıyordu.
        pub = PUB.format(v="2.0.0+50")
        self.assertEqual(self.run_cli(pub, self.REL, store={"ios": "99", "android": [1]})[0], 2)
        self.assertEqual(self.run_cli(pub, self.REL, store={"ios": [1], "android": "99"})[0], 2)
        self.assertEqual(self.run_cli(pub, self.REL, store='"99"')[0], 2)
        self.assertEqual(self.run_cli(pub, self.REL, store="99")[0], 2)

    def test_store_lists_still_work(self):
        pub = PUB.format(v="2.0.0+50")
        self.assertEqual(self.run_cli(pub, self.REL, store={"ios": [13, "14"], "android": []})[0], 0)

    def test_zero_or_negative_store_build_is_unreadable(self):
        pub = PUB.format(v="2.0.0+50")
        for bad in ({"ios": [0]}, {"ios": [-3]}, {"android": [5, 0]}, {"android": ["-1"]}):
            self.assertEqual(self.run_cli(pub, self.REL, store=bad)[0], 2, bad)

    def test_pubspec_build_below_one_is_red(self):
        code, out = self.run_cli(PUB.format(v="2.0.0+0"), [])
        self.assertEqual(code, 1, out)
        self.assertIn("build ≥ 1", out)

    def test_zero_or_negative_release_branch_build_is_unreadable(self):
        pub = PUB.format(v="2.0.0+50")
        for row in ({"ref": "origin/release/1.0.3", "version": "1.0.3+0"},
                    {"ref": "origin/release/1.0.3", "version": "1.0.3", "build": -2}):
            self.assertEqual(self.run_cli(pub, [row])[0], 2, row)

    def test_empty_release_list_in_ci_mode_is_2_not_green(self):
        pub = PUB.format(v="2.0.0+13")
        code, out = self.run_cli(pub, [], extra=("--ci",))
        self.assertEqual(code, 2, out)
        self.assertIn("yeşil SAYILMAZ", out)
        self.assertEqual(self.run_cli(pub, [])[0], 0)  # --ci yok: eski davranış
        self.assertEqual(self.run_cli(pub, self.REL, extra=("--ci",))[0], 0)


class SameTipBranchTest(GitReleaseBranchesTest):
    """OST-219 (4): HEAD ile aynı uçlu BAŞKA release dalı atlanmaz; yalnız kendi dalı atlanır."""

    def refs(self, r):
        return sorted(x["ref"] for x in crv.release_versions_from_git(r))

    def test_other_release_branch_at_the_same_tip_is_counted(self):
        r = self.repo()  # main 1.0.1+10; release/1.0.3 farklı uçta
        self.git(r, "branch", "release/1.0.9")  # main ucuyla AYNI uç, aynı sürüm+build
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(crv.main(["x", "--root", str(r)]), 1, buf.getvalue())
        self.assertIn("release/1.0.9", buf.getvalue())

    def test_current_branch_is_skipped_but_its_twin_is_counted(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "release/1.0.3")
        self.git(r, "branch", "release/1.0.4")  # release/1.0.3 ile aynı uç
        self.assertEqual(self.refs(r), ["release/1.0.4"])

    def test_detached_head_with_one_name_at_the_tip_is_itself(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "--detach", "release/1.0.3")
        self.assertEqual(self.refs(r), [])

    def test_detached_head_with_two_names_at_the_tip_counts_both(self):
        r = self.repo()
        self.git(r, "branch", "release/1.0.4", "release/1.0.3")
        self.git(r, "checkout", "-q", "--detach", "release/1.0.3")
        self.assertEqual(self.refs(r), ["release/1.0.3", "release/1.0.4"])

    def test_origin_twin_of_the_current_branch_is_still_itself(self):
        r = self.repo()
        self.git(r, "update-ref", "refs/remotes/origin/release/1.0.3", "release/1.0.3")
        self.git(r, "checkout", "-q", "release/1.0.3")
        self.assertEqual(self.refs(r), [])


class AutoCandidateTest(GitReleaseBranchesTest):
    """OST-219 (5): release/* dalında aday kuralları kendiliğinden (STORE_BUILDS_JSON)."""

    def run_main(self, r, env=None, extra=()):
        # CI'ın dal değişkenleri testi etkilemesin (release/* dalında ya da ona açılan PR'da koşabilir).
        old = {k: os.environ.get(k) for k in ("STORE_BUILDS_JSON", "OSTINATO_RELEASE_CANDIDATE",
                                              "GITHUB_REF_NAME", "GITHUB_BASE_REF", "GITHUB_HEAD_REF")}
        for k in old:
            os.environ.pop(k, None)
        os.environ.update(env or {})
        try:
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                code = crv.main(["x", "--root", str(r), "--auto-candidate", *extra])
            return code, buf.getvalue()
        finally:
            for k, v in old.items():
                os.environ.pop(k, None)
                if v is not None:
                    os.environ[k] = v

    def test_non_release_branch_is_skipped_visibly(self):
        r = self.repo()  # main
        code, out = self.run_main(r)
        self.assertEqual(code, 0, out)
        self.assertIn("sürüm adayı değil", out)

    def test_release_branch_without_store_json_is_red(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "release/1.0.3")
        code, out = self.run_main(r)
        self.assertEqual(code, 1, out)
        self.assertIn("geri okuma kanıtı yok", out)

    def test_release_branch_with_good_store_json_is_green_and_stale_is_red(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "release/1.0.3")
        good = r.parent / (r.name + "-good.json")
        stale = r.parent / (r.name + "-stale.json")
        # H-42: aday kipte env kaynağı da `read_date` taşır (tarihsiz = 2; bkz. StoreRecordTest).
        day = crv.today().isoformat()
        good.write_text(json.dumps({"read_date": day, "ios": [3], "android": [4]}), encoding="utf-8")
        stale.write_text(json.dumps({"read_date": day, "ios": [3], "android": [12]}), encoding="utf-8")
        self.addCleanup(good.unlink)
        self.addCleanup(stale.unlink)
        self.assertEqual(self.run_main(r, {"STORE_BUILDS_JSON": str(good)})[0], 0)
        self.assertEqual(self.run_main(r, {"STORE_BUILDS_JSON": str(stale)})[0], 1)
        self.assertEqual(self.run_main(r, {"STORE_BUILDS_JSON": str(r / "yok.json")})[0], 2)

    def test_env_forces_candidate_on_any_branch(self):
        r = self.repo()  # main, STORE_BUILDS_JSON yok
        code, out = self.run_main(r, {"OSTINATO_RELEASE_CANDIDATE": "1"})
        self.assertEqual(code, 1, out)

    def test_invalid_force_value_is_2_not_a_silent_skip(self):
        r = self.repo()
        for bad in ("true", "yes", "2"):
            self.assertEqual(self.run_main(r, {"OSTINATO_RELEASE_CANDIDATE": bad})[0], 2, bad)
        self.assertEqual(self.run_main(r, {"OSTINATO_RELEASE_CANDIDATE": "0"})[0], 0)

    def test_pull_request_targeting_a_release_branch_is_a_candidate(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "--detach", "main")  # PR birleşim commit'i gibi: dal yok
        code, out = self.run_main(r, {"GITHUB_REF_NAME": "7/merge", "GITHUB_BASE_REF": "release/1.0.4"})
        self.assertEqual(code, 1, out)
        self.assertIn("geri okuma kanıtı yok", out)
        code, out = self.run_main(r, {"GITHUB_REF_NAME": "7/merge", "GITHUB_BASE_REF": "main"})
        self.assertEqual(code, 0, out)

    def test_release_branch_with_build_zero_is_unreadable(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "release/1.0.3")
        (r / "pubspec.yaml").write_text(PUB.format(v="1.0.3+0"), encoding="utf-8")
        self.git(r, "commit", "-q", "-am", "sifir")
        self.git(r, "checkout", "-q", "main")
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(crv.main(["x", "--root", str(r)]), 2, buf.getvalue())


TODAY = datetime.date(2026, 12, 4)
RECORD_REL = "docs/release/store-builds.v1.json"


class StoreRecordTest(GitReleaseBranchesTest):
    """OST-219 (H-42): depoya commit'li mağaza kayıt dosyası BİRİNCİL; `read_date` ≤ 7 gün; env ikincil, en sıkı değer.

    Kapsam: yalnız `--auto-candidate` ile aday olunan kip (CI yolu). Açık `--store-builds` bayrağı eski sözleşmede
    kalır (tarih istemez). Kayıt dosyası yoksa bugünkü sözleşme aynen (KIRMIZI/atlama).
    """

    run_main = AutoCandidateTest.run_main

    def setUp(self):
        self._orig_today = getattr(crv, "today", None)
        crv.today = lambda: TODAY

        def restore():
            if self._orig_today is None:
                del crv.today
            else:
                crv.today = self._orig_today

        self.addCleanup(restore)

    def rel_repo(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "release/1.0.3")  # pubspec 1.0.3+12, aday dal
        return r

    @staticmethod
    def rec(read_date="2026-12-04", ios=(3,), android=(4,)):
        data = {"ios": list(ios), "android": list(android)}
        if read_date is not None:
            data["read_date"] = read_date
        return data

    def write_record(self, r, data):
        p = r / RECORD_REL
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(data if isinstance(data, str) else json.dumps(data), encoding="utf-8")

    def env_file(self, r, data):
        p = r.parent / (r.name + "-env.json")
        p.write_text(data if isinstance(data, str) else json.dumps(data), encoding="utf-8")
        self.addCleanup(lambda: p.unlink(missing_ok=True))
        return {"STORE_BUILDS_JSON": str(p)}

    # --- kayıt dosyası birincil -----------------------------------------------------------------
    def test_record_file_is_primary_without_env_in_candidate_mode(self):
        r = self.rel_repo()
        self.write_record(r, self.rec())
        code, out = self.run_main(r)
        self.assertEqual(code, 0, out)

    def test_pull_request_to_release_branch_uses_the_record_and_its_freshness(self):
        r = self.repo()
        self.git(r, "checkout", "-q", "--detach", "main")
        env = {"GITHUB_REF_NAME": "7/merge", "GITHUB_BASE_REF": "release/1.0.4"}
        self.write_record(r, self.rec(read_date="2026-11-20"))
        code, out = self.run_main(r, env)
        self.assertEqual(code, 1, out)
        self.assertIn("7 günden eski", out)

    # --- (a) tazelik -----------------------------------------------------------------------------
    def test_record_older_than_seven_days_is_red_and_names_date_and_age(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(read_date="2026-11-26"))  # 8 gün
        code, out = self.run_main(r)
        self.assertEqual(code, 1, out)
        self.assertIn("7 günden eski", out)
        self.assertIn("2026-11-26", out)
        self.assertIn("8 gün", out)

    def test_record_exactly_seven_days_old_is_green(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(read_date="2026-11-27"))  # 7 gün
        self.assertEqual(self.run_main(r)[0], 0)

    def test_future_dated_record_is_unreadable_2(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(read_date="2026-12-05"))
        code, out = self.run_main(r)
        self.assertEqual(code, 2, out)
        self.assertIn("yeşil SAYILMAZ", out)

    def test_candidate_record_without_or_with_malformed_date_is_unreadable_2(self):
        r = self.rel_repo()
        for bad in (None, "2026-13-01", "04.12.2026", "2026-12-4", "", 20261204, ["2026-12-04"], "bugün"):
            self.write_record(r, self.rec(read_date=bad))
            self.assertEqual(self.run_main(r)[0], 2, bad)

    def test_stale_record_is_not_checked_on_a_non_candidate_branch(self):
        r = self.repo()  # main: aday değil
        self.write_record(r, self.rec(read_date="2020-01-01"))
        code, out = self.run_main(r)
        self.assertEqual(code, 0, out)
        self.assertIn("sürüm adayı değil", out)

    # --- (b) kayıt dosyası yoksa bugünkü sözleşme ----------------------------------------------
    def test_missing_record_and_env_keeps_todays_red_in_candidate_mode(self):
        r = self.rel_repo()
        code, out = self.run_main(r)
        self.assertEqual(code, 1, out)
        self.assertIn("geri okuma kanıtı yok", out)

    # --- (c) STORE_BUILDS_JSON ikincil + en sıkı değer ---------------------------------------
    def test_env_alone_still_works_as_secondary_when_there_is_no_record(self):
        r = self.rel_repo()
        env = self.env_file(r, self.rec())
        self.assertEqual(self.run_main(r, env)[0], 0)

    def test_env_alone_is_held_to_the_same_date_rules(self):
        r = self.rel_repo()
        self.assertEqual(self.run_main(r, self.env_file(r, self.rec(read_date="2026-11-26")))[0], 1)
        self.assertEqual(self.run_main(r, self.env_file(r, self.rec(read_date=None)))[0], 2)

    def test_env_with_a_higher_build_than_the_record_is_red_strictest_wins(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(ios=(3,), android=(4,)))  # kayıt: aday 12 geçer
        env = self.env_file(r, self.rec(ios=(3,), android=(12,)))  # env: android 12 → aday 12 ≤ 12 KIRMIZI
        code, out = self.run_main(r, env)
        self.assertEqual(code, 1, out)
        self.assertIn("en sıkı", out)

    def test_record_with_a_higher_build_than_env_is_red_a_newer_record_is_not_overridden(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(ios=(3,), android=(12,)))
        env = self.env_file(r, self.rec(ios=(3,), android=(4,)))
        self.assertEqual(self.run_main(r, env)[0], 1)

    def test_record_and_env_both_fine_is_green_and_says_which_value_was_used(self):
        r = self.rel_repo()
        self.write_record(r, self.rec())
        env = self.env_file(r, self.rec(ios=(2,), android=(3,)))
        code, out = self.run_main(r, env)
        self.assertEqual(code, 0, out)
        self.assertIn("kayıt birincil", out)
        self.assertIn("en sıkı değer kullanıldı", out)

    def test_date_and_seven_day_rule_come_from_the_record_when_both_exist(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(read_date="2026-12-04"))
        env = self.env_file(r, self.rec(read_date="2020-01-01"))  # env tarihi kuralı belirlemez
        self.assertEqual(self.run_main(r, env)[0], 0)
        self.write_record(r, self.rec(read_date="2026-11-26"))
        env = self.env_file(r, self.rec(read_date="2026-12-04"))  # taze env bayat kaydı KURTARMAZ
        self.assertEqual(self.run_main(r, env)[0], 1)

    def test_unreadable_record_is_2_and_never_falls_back_to_env(self):
        r = self.rel_repo()
        env = self.env_file(r, self.rec())
        for bad in ("{bozuk", '"99"', json.dumps(self.rec(ios=(0,))), json.dumps({"ios": "99", "read_date": "2026-12-04"})):
            self.write_record(r, bad)
            self.assertEqual(self.run_main(r, env)[0], 2, bad)

    # --- gözden geçiren bulgusu (KAPI GEVŞEDİ): env, kaydın eksiğini kapatıp kırmızıyı yeşile çeviremez -----------
    def test_record_alone_must_be_complete_env_cannot_fill_an_empty_store(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(ios=(5,), android=()))  # android boş: tek başına KIRMIZI
        self.assertEqual(self.run_main(r)[0], 1)
        env = self.env_file(r, self.rec(read_date="2000-01-01", ios=(), android=(5,)))
        code, out = self.run_main(r, env)
        self.assertEqual(code, 1, out)
        self.assertIn("android için build içermiyor", out)

    def test_env_can_only_raise_the_bar_never_lower_it(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(ios=(3,), android=(4,)))
        env = self.env_file(r, self.rec(ios=(), android=()))  # boş env kaydı gevşetmez, yükseltmez
        self.assertEqual(self.run_main(r, env)[0], 0)

    def test_dangling_symlink_record_is_unreadable_2_not_absent(self):
        r = self.rel_repo()
        p = r / RECORD_REL
        p.parent.mkdir(parents=True, exist_ok=True)
        p.symlink_to(r / "yok.json")  # kopuk bağlantı: "kayıt yok" sayılıp env'e düşmemeli
        env = self.env_file(r, self.rec())
        self.assertEqual(self.run_main(r, env)[0], 2)
        self.assertEqual(self.run_main(r)[0], 2)

    def test_directory_as_record_is_unreadable_2(self):
        r = self.rel_repo()
        (r / RECORD_REL).mkdir(parents=True)
        self.assertEqual(self.run_main(r, self.env_file(r, self.rec()))[0], 2)

    def test_whitespace_only_env_is_treated_as_absent(self):
        r = self.rel_repo()
        self.write_record(r, self.rec())
        code, out = self.run_main(r, {"STORE_BUILDS_JSON": "   "})
        self.assertEqual(code, 0, out)
        self.assertNotIn("en sıkı", out)

    def test_today_is_the_utc_date(self):
        self.assertEqual(self._orig_today(), datetime.datetime.now(datetime.timezone.utc).date())

    def test_unicode_digit_and_timestamp_dates_are_unreadable_2(self):
        r = self.rel_repo()
        for bad in ("٢٠٢٦-١٢-٠٤", "2026-12-04T00:00:00Z", "2026-12-04\n", " 2026-12-04", "2026-12-04 "):
            self.write_record(r, self.rec(read_date=bad))
            self.assertEqual(self.run_main(r)[0], 2, repr(bad))

    def test_explicit_flag_with_a_record_in_the_tree_says_the_record_was_not_read(self):
        r = self.rel_repo()
        self.write_record(r, self.rec(read_date="2020-01-01"))
        f = r.parent / (r.name + "-flag2.json")
        f.write_text(json.dumps({"ios": [3], "android": [4]}), encoding="utf-8")
        self.addCleanup(lambda: f.unlink(missing_ok=True))
        code, out = self.run_main(r, extra=("--store-builds", str(f)))
        self.assertEqual(code, 0, out)  # eski sözleşme: bayrak tarih istemez
        self.assertIn("açık --store-builds", out)
        self.assertIn("kayıt okunmadı", out)

    # --- açık bayrak eski sözleşmede ---------------------------------------------------------------
    def test_explicit_store_builds_flag_keeps_the_old_contract_without_a_date(self):
        r = self.rel_repo()
        f = r.parent / (r.name + "-flag.json")
        f.write_text(json.dumps({"ios": [3], "android": [4]}), encoding="utf-8")
        self.addCleanup(f.unlink)
        code, out = self.run_main(r, extra=("--store-builds", str(f)))
        self.assertEqual(code, 0, out)

    # --- CI'da çıkış 2 de geçmez --------------------------------------------------------------------
    def test_run_gates_treats_every_nonzero_exit_of_the_candidate_gate_as_red(self):
        gates = (Path(__file__).resolve().parent / "run_gates.sh").read_text(encoding="utf-8").splitlines()
        lines = [l for l in gates if "check_release_version.py --auto-candidate" in l]
        self.assertEqual(len(lines), 1, lines)
        # `run` (py kümesi) sıfır olmayan HER çıkışı kırmızı sayar; `run_evidence` yalnız 3'ü "kanıt bekliyor" yapar.
        self.assertTrue(lines[0].startswith("run "), lines[0])
        tsv = Path(__file__).resolve().parent / "ci_pending_gates.tsv"
        pending = tsv.read_text(encoding="utf-8") if tsv.exists() else ""
        self.assertNotIn("sürüm adayı kuralları", pending)  # bekleyen listede olsa kırmızı CI'ı kırmazdı


class ShortNameTest(unittest.TestCase):
    def test_only_a_leading_origin_prefix_is_stripped(self):
        self.assertEqual(crv._short("origin/release/1.0.3"), "release/1.0.3")
        self.assertEqual(crv._short("release/1.0.3"), "release/1.0.3")
        self.assertEqual(crv._short("release/origin/q"), "release/origin/q")


if __name__ == "__main__":
    unittest.main()
