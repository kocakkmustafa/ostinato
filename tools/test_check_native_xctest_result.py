import contextlib
import copy
import io
import json
import tempfile
import unittest
from pathlib import Path

from check_native_xctest_result import main, validate_results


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
        self.assertEqual(self.run_main()[0], 1)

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


if __name__ == "__main__":
    unittest.main()
