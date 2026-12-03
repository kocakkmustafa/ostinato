"""OST-127: boyut bütçesi kapısı CI'da gerçekten bağlı mı? (çağrılmayan kapı yeşil görünür)

checks.yml'in iki release işi (android-release-build, ios-release-build) ölçüm çıkarıcısını ve
denetleyiciyi koşmalı; adım gevşetilemez (continue-on-error / || true / if: false yok). Yerel
kapı kümesi (run_gates.sh) öz-testleri ve taban doğrulamasını koşmalı.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECKS = (ROOT / ".github" / "workflows" / "checks.yml").read_text(encoding="utf-8")
GATES = (ROOT / "tools" / "run_gates.sh").read_text(encoding="utf-8")

STEP_NAME = "Boyut bütçesi (OST-127)"


def job_block(job):
    m = re.search(rf"^  {re.escape(job)}:\n(.*?)(?=^  [A-Za-z0-9_-]+:\n|\Z)", CHECKS, re.M | re.S)
    assert m, f"{job} işi yok"
    return m.group(1)


def step_block(job_text, name):
    m = re.search(rf"^      - name: {re.escape(name)}\s*\n(.*?)(?=^      - |\Z)", job_text, re.M | re.S)
    return m.group(0) if m else None


def command_lines(block):
    return "\n".join(l for l in block.splitlines() if not l.lstrip().startswith("#"))


class CiWiringTest(unittest.TestCase):
    def check_job(self, job, platform, artifact, last_build_marker):
        text = job_block(job)
        block = step_block(text, STEP_NAME)
        self.assertIsNotNone(block, f"{job}: '{STEP_NAME}' adımı yok")
        commands = command_lines(block)
        self.assertIn(f"tools/ci_size_budget.sh {platform} {artifact}", commands)
        for loosening in ("continue-on-error", "|| true", "if: false", "if: ${{"):
            self.assertNotIn(loosening, block)
        # Adım derlemeden SONRA gelmeli (artefakt oluştuktan sonra ölçülür).
        self.assertGreater(text.index(STEP_NAME), text.index(last_build_marker))

    def test_script_measures_then_gates_against_main(self):
        script = (ROOT / "tools" / "ci_size_budget.sh").read_text(encoding="utf-8")
        self.assertIn("set -euo pipefail", script)
        self.assertIn("tools/measure_bundle_sizes.py", script)
        self.assertIn("tools/check_size_budget.py --baseline tools/size_baseline.v1.json", script)
        self.assertIn("--measurement", script)
        self.assertIn("--base-baseline", script, "tabana göre kayıtsız artış denetimi bağlı olmalı")
        for loosening in ("|| true", "continue-on-error"):
            self.assertNotIn(loosening, command_lines(script))
        self.assertLess(script.index("measure_bundle_sizes.py"), script.index("check_size_budget.py"))

    def test_android_release_job_measures_and_gates(self):
        self.check_job("android-release-build", "android",
                       "build/app/outputs/bundle/release/app-release.aab",
                       "flutter build appbundle --release")

    def test_ios_release_job_measures_and_gates(self):
        self.check_job("ios-release-build", "ios", "build/ios/iphoneos/Runner.app",
                       "flutter build ios --release --no-codesign")

    def test_local_gate_set_runs_self_tests_and_baseline_validation(self):
        for needle in ("test_check_size_budget.py", "test_measure_bundle_sizes.py",
                       "test_size_budget_ci_wiring.py",
                       "tools/check_size_budget.py --baseline tools/size_baseline.v1.json"):
            self.assertIn(needle, GATES)


if __name__ == "__main__":
    unittest.main()
