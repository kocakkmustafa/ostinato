"""OST-267: ci_net_retry.py — paket sunucusu hatasında sınırlı yeniden deneme; test/derleme kırmızısını ASLA yeşile çevirmez."""
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

import ci_net_retry as r

E429 = ("> Could not GET 'https://repo.maven.apache.org/maven2/org/robolectric/nativeruntime-dist-compat/4.17/x.jar'. "
        "Received status code 429 from server: Too Many Requests")
E503 = "Could not HEAD 'https://dl.google.com/dl/android/maven2/x.pom'. Received status code 503 from server: Service Unavailable"
E_TIMEOUT = "Could not GET 'https://plugins.gradle.org/m2/x.pom'. java.net.SocketTimeoutException: Read timed out"
E_CONN = "Could not resolve com.android.tools.build:gradle:9.0. Connect to dl.google.com:443 failed: connect timed out"
E404 = "Could not GET 'https://repo.maven.apache.org/maven2/x/y/9.9/y-9.9.pom'. Received status code 404 from server: Not Found"
TEST_FAIL = "ExampleTest > boom FAILED\n    java.lang.AssertionError\n12 tests completed, 1 failed"
COMPILE_KT = "e: file:///x/Foo.kt:3:5 Unresolved reference 'bar'"
COMPILE_JAVA = "Foo.java:10: error: cannot find symbol"
COMPILE_GRADLE = "Execution failed for task ':app:compileDebugKotlin'.\n> Compilation error. See log for more details"

#: Her deneme için (çıktı, çıkış_kodu); sayaç dosyada tutulur (her deneme ayrı süreç).
SCRIPT = r"""
import json, sys
from pathlib import Path
state, behaviors = Path(sys.argv[1]), json.loads(sys.argv[2])
n = int(state.read_text()) if state.exists() else 0
state.write_text(str(n + 1))
text, code = behaviors[min(n, len(behaviors) - 1)]
print(text)
sys.exit(code)
"""


class Harness:
    def __init__(self, test):
        self.tmp = tempfile.TemporaryDirectory()
        test.addCleanup(self.tmp.cleanup)
        self.state = Path(self.tmp.name) / "n"
        self.sleeps = []
        self.out = io.StringIO()

    def attempts(self):
        return int(self.state.read_text()) if self.state.exists() else 0

    def run(self, behaviors, **kw):
        cmd = [sys.executable, "-c", SCRIPT, str(self.state), json.dumps(behaviors)]
        code = r.run(cmd, sleep=self.sleeps.append, out=self.out, **kw)
        return code, self.out.getvalue()


class ClassifyTest(unittest.TestCase):
    def test_network_symptoms_are_retriable(self):
        for text in (E429, E503, E_TIMEOUT, E_CONN, "Received status code 502 from server"):
            ok, why = r.classify(text)
            self.assertTrue(ok, text)
            self.assertTrue(why, "neden satırı boş olamaz")

    def test_gradle_task_failed_line_is_not_a_test_marker(self):
        # Ön-çözme görevi 429'da `> Task :ciResolveAll FAILED` yazar; bu test kırmızısı DEĞİL, yeniden denenmelidir.
        text = "> Task :ciResolveAll FAILED\n\nFAILURE: Build failed with an exception.\n" + E429
        self.assertTrue(r.classify(text)[0])

    def test_permanent_4xx_and_unrelated_failures_are_not_retriable(self):
        for text in (E404, "Received status code 401 from server", "Received status code 403 from server",
                     "FAILURE: Build failed with an exception.\n* What went wrong: bir şey", ""):
            self.assertFalse(r.classify(text)[0], text)

    def test_test_or_compile_markers_veto_the_retry_even_with_429(self):
        for marker in (TEST_FAIL, COMPILE_KT, COMPILE_JAVA, COMPILE_GRADLE, "There were failing tests. See the report",
                       "ExampleTest > boom FAILED"):
            self.assertFalse(r.classify(E429 + "\n" + marker)[0], marker)
            self.assertFalse(r.classify(marker + "\n" + E429)[0], marker)


class RunTest(unittest.TestCase):
    def test_429_then_success_retries_once_and_returns_zero(self):
        h = Harness(self)
        code, out = h.run([[E429, 1], ["tamam", 0]])
        self.assertEqual((code, h.attempts()), (0, 2))
        self.assertEqual(h.sleeps, [20])
        self.assertIn("::warning", out)
        self.assertIn("429", out)  # ilk 429 günlükte KALIR (gizlenmez)

    def test_persistent_429_stops_after_two_extra_attempts_with_the_exit_code(self):
        h = Harness(self)
        code, out = h.run([[E429, 7]])
        self.assertEqual((code, h.attempts()), (7, 3))
        self.assertEqual(h.sleeps, [20, 60])
        self.assertEqual(out.count("::warning"), 2)

    def test_hard_cap_of_two_retries_even_if_more_are_requested(self):
        h = Harness(self)
        code, _ = h.run([[E429, 1]], retries=50, delays=(1, 1, 1, 1))
        self.assertEqual((code, h.attempts()), (1, 3))

    def test_test_failure_together_with_429_is_not_retried(self):
        h = Harness(self)
        code, out = h.run([[TEST_FAIL + "\n" + E429, 1], ["tamam", 0]])
        self.assertEqual((code, h.attempts(), h.sleeps), (1, 1, []))
        self.assertNotIn("::warning", out)

    def test_compile_error_is_not_retried(self):
        for text in (COMPILE_KT, COMPILE_JAVA, COMPILE_GRADLE, COMPILE_KT + "\n" + E503):
            h = Harness(self)
            code, _ = h.run([[text, 3], ["tamam", 0]])
            self.assertEqual((code, h.attempts()), (3, 1), text)

    def test_unrelated_failure_exit_code_is_preserved_without_retry(self):
        h = Harness(self)
        code, _ = h.run([["bilinmeyen hata", 42], ["tamam", 0]])
        self.assertEqual((code, h.attempts()), (42, 1))

    def test_success_runs_once(self):
        h = Harness(self)
        self.assertEqual(h.run([["tamam", 0]])[0], 0)
        self.assertEqual((h.attempts(), h.sleeps), (1, []))

    def test_retry_never_flips_a_final_failure_to_success(self):
        # 429 → 429 → test kırmızısı: sonuç kırmızı (çıkış kodu son denemeninki).
        h = Harness(self)
        code, _ = h.run([[E429, 1], [E429, 1], [TEST_FAIL, 5]])
        self.assertEqual(code, 5)

    def test_timeout_kills_a_hung_attempt_and_retries_then_fails_with_124(self):
        h = Harness(self)
        cmd = [sys.executable, "-c", "import time; time.sleep(30)"]
        code = r.run(cmd, retries=1, delays=(1,), sleep=h.sleeps.append, out=h.out, timeout=1)
        self.assertEqual(code, 124)
        self.assertEqual(h.sleeps, [1])
        self.assertIn("zaman aşımı", h.out.getvalue())

    def test_missing_command_is_127_and_not_retried(self):
        h = Harness(self)
        self.assertEqual(r.run(["/yok/yok/yok"], sleep=h.sleeps.append, out=h.out), 127)
        self.assertEqual(h.sleeps, [])

    def test_main_needs_a_command_after_double_dash(self):
        self.assertEqual(r.main([]), 2)
        self.assertEqual(r.main(["--"]), 2)
        self.assertEqual(r.main(["--", sys.executable, "-c", "raise SystemExit(0)"]), 0)


if __name__ == "__main__":
    unittest.main()
