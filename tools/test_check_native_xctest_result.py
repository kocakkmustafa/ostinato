import contextlib
import copy
import io
import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

import check_native_xctest_result as cnx
from check_native_xctest_result import main, validate_results

ROOT = Path(__file__).resolve().parent.parent
SHA = "0123456789abcdef0123456789abcdef01234567"


EXPECTED = "RunnerTests/PracticeAudioArbiterTests/testExactRetiredUserRetryDispatchesCloseThenSettlesOnlyAfterReadback"


class NativeResultGateTest(unittest.TestCase):
    def setUp(self):
        self.summary = {"totalTestCount": 1, "passedTests": 1,
                        "failedTests": 0, "result": "Passed"}
        self.leaf = {"name": EXPECTED.split("/")[-1] + "()",
                     "nodeType": "Test Case", "result": "Passed"}
        self.suite = {"name": "PracticeAudioArbiterTests", "nodeType": "Test Suite",
                      "children": [self.leaf]}
        self.tree = {"testNodes": [{"name": "Runner", "nodeType": "Test Plan",
                                   "children": [{"name": "RunnerTests.xctest",
                                                 "nodeType": "Unit test bundle",
                                                 "children": [self.suite]}]}]}

    def test_exact_named_passed_leaf_is_accepted(self):
        self.assertEqual(validate_results(self.summary, self.tree, [EXPECTED]), [])

    def test_historical_zero_test_success_is_rejected(self):
        summary = {"totalTestCount": 0, "passedTests": 0,
                   "failedTests": 0, "result": "unknown"}
        tree = {"testNodes": [{"name": "Runner", "nodeType": "Test Plan",
                               "result": "unknown"}]}
        self.assertTrue(validate_results(summary, tree, [EXPECTED]))

    def test_same_method_in_wrong_class_is_rejected(self):
        self.suite["name"] = "RunnerTests"
        self.assertTrue(validate_results(self.summary, self.tree, [EXPECTED]))

    def test_plan_labels_cannot_impersonate_a_bundle_or_class(self):
        for target in (self.tree["testNodes"][0]["children"][0], self.suite):
            with self.subTest(target=target["name"]):
                kind = target["nodeType"]
                target["nodeType"] = "Test Plan"
                self.assertTrue(validate_results(self.summary, self.tree, [EXPECTED]))
                target["nodeType"] = kind

    def test_impossible_count_and_missing_intent_are_rejected(self):
        self.assertTrue(validate_results({**self.summary, "passedTests": 2}, self.tree, [EXPECTED]))
        self.assertTrue(validate_results(self.summary, self.tree, []))
        self.assertTrue(validate_results(self.summary, self.tree, [EXPECTED, EXPECTED]))

    def test_skipped_intended_case_cannot_borrow_another_pass(self):
        self.leaf["result"] = "Skipped"
        self.suite["children"].append({"name": "testOther()", "nodeType": "Test Case",
                                      "result": "Passed"})
        self.summary["totalTestCount"] = 2
        self.assertTrue(validate_results(self.summary, self.tree, [EXPECTED]))

    def test_duplicate_leaf_is_rejected(self):
        self.suite["children"].append(copy.deepcopy(self.leaf))
        self.summary.update(totalTestCount=2, passedTests=2)
        self.assertTrue(validate_results(self.summary, self.tree, [EXPECTED]))

    def test_overall_failure_and_malformed_counts_are_rejected(self):
        for change in ({"failedTests": 1}, {"result": "Failed"},
                       {"totalTestCount": True}, {"passedTests": "1"}):
            with self.subTest(change=change):
                self.assertTrue(validate_results({**self.summary, **change}, self.tree, [EXPECTED]))


class MainCliTest(unittest.TestCase):
    """OST-129: `main()` / dosya yolu seviyesi, sentetik xcresulttool JSON'u ile (gerçek XCTest koşusu H1'dedir).

    Sonuç konumu H1 arayüzüyle belirlenecek: varsayılan konum YOK, yol yalnız argümanla gelir.
    Hiç dosya yok → 3 "KANIT BEKLİYOR" (geçti DEĞİL); yarım/boş/bozuk dosya ve eksik argüman → asla 0.
    """

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.dir = Path(self._tmp.name)
        self.summary_path = self.dir / "summary.json"
        self.tests_path = self.dir / "tests.json"
        base = NativeResultGateTest("test_exact_named_passed_leaf_is_accepted")
        base.setUp()
        self.summary, self.tree = base.summary, base.tree

    def write(self, summary=None, tree=None):
        self.summary_path.write_text(json.dumps(self.summary if summary is None else summary))
        self.tests_path.write_text(json.dumps(self.tree if tree is None else tree))

    def run_main(self, *extra, expected=(EXPECTED,)):
        argv = ["--summary-json", str(self.summary_path), "--tests-json", str(self.tests_path)]
        for item in expected:
            argv += ["--expected", item]
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = main([*argv, *extra])
        return code, out.getvalue()

    def test_green_synthetic_result_exits_zero_with_pass_marker(self):
        self.write()
        code, out = self.run_main()
        self.assertEqual(code, 0)
        self.assertIn("PASS_NATIVE_TEST_EVIDENCE", out)

    def test_zero_tests_exits_one_with_fail_marker(self):
        self.write({"totalTestCount": 0, "passedTests": 0, "failedTests": 0, "result": "unknown"},
                   {"testNodes": []})
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("FAIL_NATIVE_TEST_EVIDENCE", out)

    def test_failed_intended_case_exits_one(self):
        self.tree["testNodes"][0]["children"][0]["children"][0]["children"][0]["result"] = "Failed"
        self.summary.update(passedTests=0, failedTests=1, result="Failed")
        self.write()
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("FAIL_NATIVE_TEST_EVIDENCE", out)

    def test_no_result_files_exit_three_waiting_never_a_pass(self):
        # Sonuç dosyası yeri KARARSIZ (Orchestration 2026-12-03): dosya yoksa "KANIT BEKLİYOR", çıkış 3 =
        # yeşil de kırmızı da değil (OST-211 kalıbı). 3 hiçbir kapıda "geçti" sayılmaz.
        code, out = self.run_main()  # hiçbir dosya yazılmadı
        self.assertEqual(code, 3)
        self.assertIn("KANIT BEKLİYOR", out)
        self.assertNotIn("PASS_NATIVE_TEST_EVIDENCE", out)

    def test_only_one_of_the_two_files_present_is_red_not_waiting(self):
        self.write()
        self.tests_path.unlink()
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("FAIL_NATIVE_TEST_EVIDENCE", out)

    def test_waiting_code_is_distinct_from_green_and_red(self):
        self.write()
        green = self.run_main()[0]
        self.tests_path.unlink()
        self.summary_path.unlink()
        waiting = self.run_main()[0]
        self.assertEqual(len({green, waiting, 1}), 3)

    def test_summary_claiming_zero_tests_cannot_be_overridden_by_a_passed_leaf_in_the_tree(self):
        self.write({"totalTestCount": 0, "passedTests": 0, "failedTests": 0, "result": "Passed"})
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("FAIL_NATIVE_TEST_EVIDENCE", out)

    def test_malformed_json_exits_one(self):
        self.summary_path.write_text("{not json")
        self.tests_path.write_text("{}")
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("FAIL_NATIVE_TEST_EVIDENCE", out)

    def test_empty_files_exit_one(self):
        self.summary_path.write_text("")
        self.tests_path.write_text("")
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("summary.json boş", out)
        self.assertIn("tests.json boş", out)

    def test_missing_and_cut_files_are_named_without_their_folder(self):
        self.write()
        self.tests_path.write_text(self.tests_path.read_text()[:-9])
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("tests.json bozuk ya da kesilmiş", out)
        self.tests_path.unlink()
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("tests.json yok", out)
        self.assertNotIn(str(self.dir), out)

    def test_missing_expected_argument_is_a_usage_error_not_a_pass(self):
        self.write()
        with self.assertRaises(SystemExit) as ctx:
            self.run_main(expected=())
        self.assertNotIn(ctx.exception.code, (0, None))

    def test_no_default_result_location(self):
        with self.assertRaises(SystemExit) as ctx:
            out = io.StringIO()
            with contextlib.redirect_stderr(out):
                main(["--expected", EXPECTED])
        self.assertNotIn(ctx.exception.code, (0, None))


def raw_result():
    """`xcresulttool get test-results summary|tests` biçiminde yeşil sonuç; cihaz adı ve kimliği taşır."""
    suites = {}
    for identifier in cnx.EXPECTED_TESTS:
        _, owner, test = identifier.split("/")
        suites.setdefault(owner, []).append({
            "name": test + "()", "nodeType": "Test Case", "result": "Passed", "duration": "0,01s",
            "nodeIdentifier": f"{owner}/{test}()", "children": [{"name": "zzsecretzz", "nodeType": "Failure Message"}]})
    count = len(cnx.EXPECTED_TESTS)
    device = {"deviceId": "00008110-001A2B3C4D5E6F78", "deviceName": "zzsecretzz", "modelName": "iPhone 15 Pro"}
    summary = {"result": "Passed", "totalTestCount": count, "passedTests": count, "failedTests": 0, "skippedTests": 0,
               "expectedFailures": 0, "environmentDescription": "zzsecretzz", "startTime": 1.5,
               "devicesAndConfigurations": [{"device": device}], "testFailures": []}
    tests = {"devices": [device], "testPlanConfigurations": [], "testNodes": [
        {"name": "Test Scheme Action", "nodeType": "Test Plan", "result": "Passed", "children": [
            {"name": "RunnerTests", "nodeType": "Unit test bundle", "result": "Passed", "children": [
                {"name": owner, "nodeType": "Test Suite", "result": "Passed", "children": cases}
                for owner, cases in suites.items()]}]}]}
    return summary, tests


def good_meta():
    return {"commit": SHA, "dirty": False, "device": {"model": "iPhone 15 Pro", "os": "iOS 17.5"},
            "started": "2026-12-01T08:00:00Z", "finished": "2026-12-01T08:05:00Z", "flutter": "3.38.0"}


class ExpectedListTest(unittest.TestCase):
    def test_pinned_list_equals_the_swift_sources(self):
        found, owner = [], None
        for path in sorted((ROOT / "ios" / "RunnerTests").rglob("*.swift")):
            for line in path.read_text(encoding="utf-8").splitlines():
                match = re.match(r"\s*(?:final )?class (\w+): XCTestCase", line)
                owner = match[1] if match else owner
                match = re.match(r"\s*(?:@\w+ )*(?:\w+ )*func (test\w*)\(\)", line)
                if match:
                    found.append(f"RunnerTests/{owner}/{match[1]}")
        self.assertEqual(sorted(found), sorted(cnx.EXPECTED_TESTS))
        self.assertEqual(len(set(found)), len(found))


class HandOverTest(unittest.TestCase):
    """O2-100: H1 teslim klasörü — sabit biçim, izinli alanlar, kişisel veri yok."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.root = self.tmp / "evidence"
        self.dir = self.root / SHA
        self.dir.mkdir(parents=True)

    def call(self, *argv):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = main([str(a) for a in argv])
        self.assertNotIn("zzsecretzz", out.getvalue())
        self.assertNotIn(str(self.tmp), out.getvalue())
        return code, out.getvalue()

    def fill(self):
        summary, tests = raw_result()
        (self.dir / "summary.json").write_text(json.dumps(cnx.clean_summary(summary)), encoding="utf-8")
        (self.dir / "tests.json").write_text(json.dumps(cnx.clean_tests(tests)), encoding="utf-8")
        (self.dir / "meta.json").write_text(json.dumps(good_meta()), encoding="utf-8")

    def change(self, name, edit):
        self.fill()
        value = json.loads((self.dir / name).read_text(encoding="utf-8"))
        edit(value)
        (self.dir / name).write_text(json.dumps(value), encoding="utf-8")
        return self.call("--result", self.dir)

    def test_sanitize_keeps_no_device_time_or_message_and_the_result_is_green(self):
        summary, tests = raw_result()
        (self.tmp / "s").write_text(json.dumps(summary), encoding="utf-8")
        (self.tmp / "t").write_text(json.dumps(tests), encoding="utf-8")
        code, out = self.call("--sanitize", self.tmp / "s", self.tmp / "t", self.dir)
        self.assertEqual(code, 0, out)
        (self.dir / "meta.json").write_text(json.dumps(good_meta()), encoding="utf-8")
        text = "".join(p.read_text(encoding="utf-8") for p in self.dir.iterdir())
        for word in ("zzsecretzz", "00008110", "startTime", "duration", "devices"):
            self.assertNotIn(word, text)
        for argv in (("--result", self.dir, "--expect-commit", SHA), ("--latest", "--evidence-root", self.root)):
            code, out = self.call(*argv)
            self.assertEqual(code, 0, out)
            self.assertIn("PASS_NATIVE_TEST_EVIDENCE", out)

    def test_each_kind_of_broken_file_stops_with_its_own_message(self):
        for name in ("summary.json", "tests.json", "meta.json"):
            for kind, needle in (("missing", "yok"), ("empty", "boş"), ("damaged", "bozuk"), ("cut", "kesilmiş")):
                with self.subTest(name=name, kind=kind):
                    self.fill()
                    path = self.dir / name
                    text = path.read_text(encoding="utf-8")
                    if kind == "missing":
                        path.unlink()
                    else:
                        path.write_text({"empty": "", "damaged": "zzsecretzz" + text, "cut": text[:-7]}[kind],
                                        encoding="utf-8")
                    for argv in (("--result", self.dir), ("--latest", "--evidence-root", self.root)):
                        code, out = self.call(*argv)
                        self.assertEqual(code, 2, out)
                        self.assertRegex(out, rf"{re.escape(name)} .*{needle}")

    def test_no_hand_over_is_waiting_and_a_misplaced_one_is_not(self):
        shutil.rmtree(self.dir)
        code, out = self.call("--latest", "--evidence-root", self.root)
        self.assertEqual(code, 3)
        self.assertIn("KANIT BEKLİYOR", out)
        (self.root / "summary.json").write_text("{}", encoding="utf-8")
        self.assertEqual(self.call("--latest", "--evidence-root", self.root)[0], 2)

    def test_fields_outside_the_fixed_format_are_red(self):
        code, out = self.change("summary.json", lambda v: v.update(deviceName="zzsecretzz"))
        self.assertEqual(code, 1, out)
        self.assertIn("izinli olmayan alan", out)
        self.assertEqual(self.change("tests.json", lambda v: v.update(devices=[]))[0], 1)
        self.assertEqual(self.change("tests.json", lambda v: v["testNodes"][0].update(details="zzsecretzz"))[0], 1)
        self.assertEqual(self.change("tests.json", lambda v: v["testNodes"][0].update(name="/zzsecretzz"))[0], 1)
        self.fill()
        path = self.dir / "summary.json"
        path.write_text('{"result": "zzsecretzz", ' + path.read_text(encoding="utf-8")[1:], encoding="utf-8")
        self.assertEqual(self.call("--result", self.dir)[0], 2, "yinelenen alan ilk değeri gizler")
        self.fill()
        (self.dir / "run.log").write_text("x", encoding="utf-8")
        self.assertEqual(self.call("--result", self.dir)[0], 1)

    def test_lost_failed_or_extra_tests_are_red(self):
        def cases(tree):
            return tree["testNodes"][0]["children"][0]["children"][0]["children"]

        self.assertEqual(self.change("tests.json", lambda v: cases(v).pop())[0], 1)
        self.assertEqual(self.change("tests.json", lambda v: cases(v)[0].update(result="Failed"))[0], 1)
        self.assertEqual(self.change("tests.json", lambda v: cases(v).append(
            {"nodeType": "Test Case", "name": "testNew()", "result": "Passed"}))[0], 1)
        self.assertEqual(self.change("summary.json", lambda v: v.update(totalTestCount=46, passedTests=46))[0], 1)
        self.assertEqual(self.change("summary.json", lambda v: v.update(failedTests=1, passedTests=44))[0], 1)

    def test_meta_follows_the_shared_rules_and_names_an_ios_device(self):
        for edit in (lambda v: v.update(dirty=True), lambda v: v.update(commit="f" * 40), lambda v: v.update(host="x"),
                     lambda v: v["device"].update(model="iPhone zzsecretzz"), lambda v: v.update(device="x"),
                     lambda v: v["device"].update(model="Pixel 8", os="Android 14"),
                     lambda v: v.update(started="2099-01-01T00:00:00Z", finished="2099-01-01T00:05:00Z")):
            code, out = self.change("meta.json", edit)
            code = code or self.call("--latest", "--evidence-root", self.root)[0]
            self.assertEqual(code, 1, out)

    def test_sanitize_refuses_unknown_nodes_and_unreadable_input(self):
        summary, tests = raw_result()
        tests["testNodes"][0]["children"][0]["nodeType"] = "Device"
        (self.tmp / "s").write_text(json.dumps(summary), encoding="utf-8")
        (self.tmp / "t").write_text(json.dumps(tests), encoding="utf-8")
        code, out = self.call("--sanitize", self.tmp / "s", self.tmp / "t", self.dir)
        self.assertEqual(code, 2, out)
        self.assertIn("tanınmayan düğüm türü", out)
        self.assertEqual(list(self.dir.iterdir()), [])
        (self.tmp / "s").write_text("", encoding="utf-8")
        self.assertIn("s boş", self.call("--sanitize", self.tmp / "s", self.tmp / "t", self.dir)[1])

    def test_raw_file_arguments_cannot_be_mixed_with_the_hand_over_mode(self):
        self.fill()
        with self.assertRaises(SystemExit) as ctx:
            self.call("--result", self.dir, "--expected", EXPECTED)
        self.assertNotIn(ctx.exception.code, (0, None))

    def test_real_evidence_tree_is_green_or_absent(self):
        self.assertIn(self.call("--latest")[0], (0, 3))


class H1ScriptTest(unittest.TestCase):
    """O2-100: `tools/h1_xctest_run.sh` sahte Flutter/Xcode araçlarıyla baştan sona koşar."""

    TOOLS = {
        "flutter": '[ "$1" != --version ] || echo \'{"frameworkVersion": "3.38.0"}\'',
        "xcodebuild": 'echo "$*"; exit "$FAKE_EXIT"',
        "xcrun": 'cat "$FAKE_DIR/$4.json"',
    }

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo, self.side = Path(tmp.name) / "repo", Path(tmp.name) / "side"
        (self.repo / "tools").mkdir(parents=True)
        (self.side / "bin").mkdir(parents=True)
        for name in ("h1_xctest_run.sh", "check_native_xctest_result.py", "check_integration_result.py"):
            shutil.copy(ROOT / "tools" / name, self.repo / "tools" / name)
        project = self.repo / "ios" / "Runner.xcodeproj" / "project.pbxproj"
        project.parent.mkdir(parents=True)
        project.write_text("DEVELOPMENT_TEAM = TEAM12345;\n", encoding="utf-8")
        for name, body in self.TOOLS.items():
            (self.side / "bin" / name).write_text("#!/bin/sh\n" + body + "\n", encoding="utf-8")
            (self.side / "bin" / name).chmod(0o755)
        for args in (("init", "-q"), ("add", "-A"),
                     ("-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false",
                      "commit", "-qm", "x")):
            subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True)
        self.root = self.repo / "docs" / "evidence" / "xctest"

    def run_script(self, summary, tests, status=0, model="iPhone 15 Pro", system="iOS 17.5"):
        (self.side / "summary.json").write_text(summary, encoding="utf-8")
        (self.side / "tests.json").write_text(tests, encoding="utf-8")
        env = {**os.environ, "PATH": f"{self.side / 'bin'}{os.pathsep}{os.environ['PATH']}",
               "FAKE_DIR": str(self.side), "FAKE_EXIT": str(status), "TMPDIR": str(self.side)}
        return subprocess.run(["bash", str(self.repo / "tools" / "h1_xctest_run.sh"), "device-id-zz", model,
                               system], cwd=self.side, env=env, capture_output=True, text=True, timeout=60)

    def test_a_green_run_leaves_the_three_checked_files_and_no_raw_output(self):
        done = self.run_script(*map(json.dumps, raw_result()))
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn("DEVELOPMENT_TEAM=TEAM12345", done.stdout)
        (folder,) = self.root.iterdir()
        self.assertEqual(sorted(p.name for p in folder.iterdir()), ["meta.json", "summary.json", "tests.json"])
        for path in folder.iterdir():
            self.assertNotRegex(path.read_text(encoding="utf-8"), "zzsecretzz|device-id-zz|00008110")
        self.assertEqual(sorted(p.name for p in self.side.iterdir()), ["bin", "summary.json", "tests.json"])

    def test_empty_or_cut_tool_output_stops_and_leaves_nothing(self):
        summary, tests = map(json.dumps, raw_result())
        for pair, needle in ((("", ""), "summary.json boş"), ((summary, tests[:-5]), "tests.json bozuk ya da kesilmiş")):
            with self.subTest(needle=needle):
                done = self.run_script(*pair)
                self.assertEqual(done.returncode, 67, done.stdout + done.stderr)
                self.assertIn(needle, done.stdout)
                self.assertFalse(self.root.exists() and list(self.root.iterdir()))

    def test_a_wrong_model_stops_before_the_run_and_another_hand_over_is_not_dirt(self):
        other = self.repo / "docs" / "evidence" / "integration" / SHA
        other.mkdir(parents=True)
        (other / "meta.json").write_text("{}", encoding="utf-8")
        self.assertEqual(self.run_script(*map(json.dumps, raw_result()), model="Someones phone").returncode, 64)
        self.assertEqual(self.run_script(*map(json.dumps, raw_result()), system="Android 14").returncode, 64)
        self.assertFalse(self.root.exists())
        self.assertEqual(self.run_script(*map(json.dumps, raw_result())).returncode, 0)

    def test_a_failed_run_is_never_green(self):
        done = self.run_script(*map(json.dumps, raw_result()), status=65)
        self.assertEqual(done.returncode, 65)
        self.assertIn("koşu komutu başarısız", done.stderr)
        self.assertEqual(list(self.root.iterdir()), [], "başarısız koşu yeşil denetlenen klasör bırakamaz")

    def test_the_script_names_no_local_path(self):
        text = (ROOT / "tools" / "h1_xctest_run.sh").read_text(encoding="utf-8")
        self.assertNotRegex(text, "/" + "Users/|/" + "home/")


if __name__ == "__main__":
    unittest.main()
