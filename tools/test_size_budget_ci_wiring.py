"""OST-127: boyut bütçesi kapısı CI'da gerçekten bağlı mı? (çağrılmayan kapı yeşil görünür)

Bekçi KATI biçimdir: iki release işindeki adım yalnız `name` + tek `run` satırından oluşur (koşul,
env, shell, continue-on-error, `|| :` gibi eklemeler kırmızı); betiğin komut satırları birebir
beklenen listedir (kapıyı sessizce kapatan bir satır eklemek bu testi kırar, böylece PR'da
görünür bir değişiklik olur); yerel kapı kümesi satırları tam biçimde bulunmalıdır.
"""
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECKS_PATH = ROOT / ".github" / "workflows" / "checks.yml"
SCRIPT_PATH = ROOT / "tools" / "ci_size_budget.sh"
GATES_PATH = ROOT / "tools" / "run_gates.sh"

STEP_NAME = "Boyut bütçesi (OST-127)"

EXPECTED_SCRIPT = [
    "set -euo pipefail",  # kabuk satırı `#` ile başlar: code_lines'a girmez, ayrıca denetlenir
    'platform="${1:?platform (android|ios) gerekli}"',
    'artifact="${2:?artefakt yolu gerekli}"',
    'work="${RUNNER_TEMP:-$(mktemp -d)}"',
    'measurement="$work/size-measurement-$platform.json"',
    'python3 tools/measure_bundle_sizes.py "$platform" "$artifact" --out "$measurement"',
    'cat "$measurement"',
    'if [ "${GITHUB_ACTIONS:-}" = "true" ]; then',
    "  git fetch --no-tags --depth=1 origin main",
    "  main_ref=FETCH_HEAD",
    "else",
    "  main_ref=origin/main",
    '  git rev-parse --verify --quiet "$main_ref^{commit}" >/dev/null || '
    '{ echo "OKUNAMADI: yerelde origin/main yok" >&2; exit 2; }',
    "fi",
    'base="$work/size-baseline.base.json"',
    'if git cat-file -e "$main_ref:tools/size_baseline.v1.json" 2>/dev/null; then',
    '  git show "$main_ref:tools/size_baseline.v1.json" > "$base"',
    "else",
    "  echo \"BİLGİ: main'de tools/size_baseline.v1.json yok (ilk PR) — taban kendisiyle karşılaştırılıyor\"",
    '  cp tools/size_baseline.v1.json "$base"',
    "fi",
    "python3 tools/check_size_budget.py --baseline tools/size_baseline.v1.json \\",
    '  --measurement "$measurement" --base-baseline "$base"',
]

EXPECTED_GATE_LINES = [
    'run "boyut bütçesi tabanı geçerli (OST-127; tavan kuraldan yeniden hesaplanır)" '
    "python3 -B tools/check_size_budget.py --baseline tools/size_baseline.v1.json",
    'run "boyut bütçesi denetleyici öz-testi (OST-127)" '
    "python3 -B -m unittest discover -s tools -p test_check_size_budget.py",
    'run "boyut ölçüm çıkarıcı öz-testi (OST-127)" '
    "python3 -B -m unittest discover -s tools -p test_measure_bundle_sizes.py",
    'run "boyut bütçesi CI bağlama bekçisi (OST-127)" '
    "python3 -B -m unittest discover -s tools -p test_size_budget_ci_wiring.py",
]


def job_block(checks_text, job):
    m = re.search(rf"^  {re.escape(job)}:\n(.*?)(?=^  [A-Za-z0-9_-]+:\n|\Z)", checks_text, re.M | re.S)
    return m.group(1) if m else None


def step_block(job_text, name):
    m = re.search(rf"^      - name: {re.escape(name)}\s*\n(.*?)(?=^      - |^  [A-Za-z0-9_-]+:\n|\Z)",
                  job_text, re.M | re.S)
    return m.group(0) if m else None


def code_lines(text):
    """Boş ve `#` yorum satırları dışındaki satırlar (sağdaki boşluk atılır)."""
    return [l.rstrip() for l in text.splitlines() if l.strip() and not l.lstrip().startswith("#")]


def step_problems(checks_text, job, platform, artifact, last_build_marker):
    text = job_block(checks_text, job)
    if text is None:
        return [f"{job} işi yok"]
    if text.count(STEP_NAME) != 1:
        return [f"{job}: '{STEP_NAME}' adımı tam bir kez olmalı"]
    block = step_block(text, STEP_NAME)
    if block is None:
        return [f"{job}: '{STEP_NAME}' adımı yorum satırında ya da biçimsiz"]
    expected = [f"      - name: {STEP_NAME}",
                f"        run: tools/ci_size_budget.sh {platform} {artifact}"]
    problems = []
    if code_lines(block) != expected:
        problems.append(f"{job}: adım yalnız name + tek run satırı olmalı: {code_lines(block)}")
    if last_build_marker not in text or text.index(STEP_NAME) < text.index(last_build_marker):
        problems.append(f"{job}: adım derlemeden SONRA gelmeli")
    return problems


def script_problems(script_text):
    lines = script_text.splitlines()
    problems = []
    if not lines or lines[0] != "#!/usr/bin/env bash":
        problems.append("betiğin ilk satırı kabuk satırı olmalı")
    if code_lines(script_text) != EXPECTED_SCRIPT:
        problems.append("betiğin komut satırları beklenen listeyle birebir eşleşmeli")
    return problems


def gate_problems(gates_text):
    present = set(gates_text.splitlines())
    return [f"run_gates.sh'ta satır yok: {l[:60]}" for l in EXPECTED_GATE_LINES if l not in present]


REAL_CHECKS = CHECKS_PATH.read_text(encoding="utf-8")
REAL_SCRIPT = SCRIPT_PATH.read_text(encoding="utf-8")
REAL_GATES = GATES_PATH.read_text(encoding="utf-8")

ANDROID = ("android-release-build", "android",
           "build/app/outputs/bundle/release/app-release.aab", "flutter build appbundle --release")
IOS = ("ios-release-build", "ios", "build/ios/iphoneos/Runner.app",
       "flutter build ios --release --no-codesign")


class RealWiringTest(unittest.TestCase):
    def test_android_release_job_measures_and_gates(self):
        self.assertEqual(step_problems(REAL_CHECKS, *ANDROID), [])

    def test_ios_release_job_measures_and_gates(self):
        self.assertEqual(step_problems(REAL_CHECKS, *IOS), [])

    def test_script_is_exactly_the_reviewed_one(self):
        self.assertEqual(script_problems(REAL_SCRIPT), [])

    def test_local_gate_set_has_the_four_lines(self):
        self.assertEqual(gate_problems(REAL_GATES), [])

    def test_the_four_gates_are_really_listed_in_the_py_set(self):
        # Satırların metin olarak durması yetmez: run_gates.sh --list (ölü satır listede yok).
        listed = subprocess.run(["bash", "tools/run_gates.sh", "--list"], cwd=ROOT,
                                capture_output=True, text=True, timeout=120, check=True).stdout
        pairs = {tuple(l.split("\t")) for l in listed.splitlines() if "\t" in l}
        for line in EXPECTED_GATE_LINES:
            name = re.match(r'run "([^"]+)"', line).group(1)
            self.assertIn((name, "py"), pairs)


class FetchOnlyInCiTest(unittest.TestCase):
    """O2-086: `git fetch --depth=1` ortak klonu sığ yapar; yalnız GitHub koşucusunda çalışır.

    Betik gerçekten koşar; `git` ve `python3` çağrıları kaydeden sahte komutlardır (ağ yok).
    """

    def run_script(self, script_text, github_actions, has_main=True):
        with tempfile.TemporaryDirectory() as tmp:
            folder, log = Path(tmp), Path(tmp) / "git.log"
            git = f'echo "$*" >> "{log}"\n' + ("" if has_main else '[ "$1" != rev-parse ] || exit 1\n')
            python = 'while [ $# -gt 0 ]; do [ "$1" != --out ] || : > "$2"; shift; done\n'
            for name, body in (("git", git), ("python3", python)):
                (folder / name).write_text("#!/bin/bash\n" + body, encoding="utf-8")
                (folder / name).chmod(0o755)
            env = {"PATH": f"{tmp}:/usr/bin:/bin", "RUNNER_TEMP": tmp}
            if github_actions is not None:
                env["GITHUB_ACTIONS"] = github_actions
            result = subprocess.run(["bash", "-c", script_text, "ci_size_budget.sh", "android", "x.aab"], cwd=ROOT,
                                    env=env, capture_output=True, text=True, timeout=60)
            return result.returncode, log.read_text(encoding="utf-8")

    def test_ci_fetches_and_compares_with_the_fetched_main(self):
        code, calls = self.run_script(REAL_SCRIPT, "true")
        self.assertEqual(code, 0)
        self.assertIn("fetch --no-tags --depth=1 origin main", calls)
        self.assertIn("show FETCH_HEAD:tools/size_baseline.v1.json", calls)

    def test_outside_ci_nothing_is_fetched(self):
        for value in (None, "", "false"):
            with self.subTest(value=value):
                code, calls = self.run_script(REAL_SCRIPT, value)
                self.assertEqual(code, 0)
                self.assertNotIn("fetch", calls)
                self.assertIn("show origin/main:tools/size_baseline.v1.json", calls)

    def test_outside_ci_without_origin_main_is_unreadable(self):
        code, calls = self.run_script(REAL_SCRIPT, None, has_main=False)
        self.assertEqual(code, 2)
        self.assertNotIn("show", calls)

    def test_a_fetch_outside_ci_would_be_seen(self):
        old = REAL_SCRIPT.replace('if [ "${GITHUB_ACTIONS:-}" = "true" ]; then', "if true; then", 1)
        self.assertIn("fetch", self.run_script(old, None)[1])


class SabotageTest(unittest.TestCase):
    """Bekçi kendisi ısırıyor mu: her gevşetme/kaybolma biçimi kırmızı olmalı."""

    def mutate_step(self, job, extra_line):
        block = step_block(job_block(REAL_CHECKS, job[0]), STEP_NAME)
        mutated = block.replace(f"      - name: {STEP_NAME}\n",
                                f"      - name: {STEP_NAME}\n{extra_line}\n", 1)
        return REAL_CHECKS.replace(block, mutated, 1)

    def test_extra_step_keys_are_red(self):
        for job in (ANDROID, IOS):
            for extra in ("        if: github.event_name == 'push'",
                          "        if: github.ref == 'refs/heads/main'",
                          "        continue-on-error: true",
                          "        shell: bash {0}",
                          "        env:\n          X: y"):
                with self.subTest(job=job[0], extra=extra):
                    self.assertTrue(step_problems(self.mutate_step(job, extra), *job))

    def test_run_line_tampering_is_red(self):
        for job in (ANDROID, IOS):
            original = f"        run: tools/ci_size_budget.sh {job[1]} {job[2]}"
            for tampered in (original + " || :", original + " || exit 0", original + "; true",
                             "        run: echo " + original.split("run: ", 1)[1],
                             original.replace("tools/ci_size_budget.sh", "true tools/ci_size_budget.sh")):
                with self.subTest(job=job[0], run=tampered):
                    self.assertTrue(step_problems(REAL_CHECKS.replace(original, tampered, 1), *job))

    def test_removed_or_commented_out_step_is_red(self):
        for job in (ANDROID, IOS):
            block = step_block(job_block(REAL_CHECKS, job[0]), STEP_NAME)
            commented = "".join("      # " + l.strip() + "\n" for l in block.splitlines())
            for text in (REAL_CHECKS.replace(block, "", 1), REAL_CHECKS.replace(block, commented, 1)):
                with self.subTest(job=job[0]):
                    self.assertTrue(step_problems(text, *job))

    def test_step_before_the_build_is_red(self):
        anchor = "      - run: flutter pub get --enforce-lockfile\n"
        for job in (ANDROID, IOS):
            with self.subTest(job=job[0]):
                jt = job_block(REAL_CHECKS, job[0])
                block = step_block(jt, STEP_NAME)
                moved = jt.replace(block, "", 1)
                self.assertIn(anchor, moved)
                moved = moved.replace(anchor, anchor + block, 1)
                text = REAL_CHECKS.replace(jt, moved, 1)
                problems = step_problems(text, *job)
                # Tek nedeni SIRA olmalı (adım hâlâ aynı işte ve tam bir kez).
                self.assertEqual(len(problems), 1, problems)
                self.assertIn("SONRA", problems[0])

    def test_script_sabotage_is_red(self):
        for needle, replacement in (
            ("set -euo pipefail\n", "set -euo pipefail\nexit 0\n"),
            ("set -euo pipefail\n", "set -uo pipefail\n"),
            ("main_ref=FETCH_HEAD", "main_ref=HEAD"),
            ('= "true" ]', '= "never" ]'),
            ("if git cat-file", "if false; then :; elif git cat-file"),
            ("--measurement \"$measurement\" --base-baseline \"$base\"",
             "--measurement \"$measurement\"  # --base-baseline \"$base\""),
            ("python3 tools/check_size_budget.py", "python3 tools/check_size_budget.py --help #"),
            ("cat \"$measurement\"\n", "cat \"$measurement\"\nexit 0; true\n"),
        ):
            with self.subTest(needle=needle):
                self.assertIn(needle, REAL_SCRIPT)
                self.assertTrue(script_problems(REAL_SCRIPT.replace(needle, replacement, 1)))

    def test_missing_or_commented_gate_lines_are_red(self):
        for line in EXPECTED_GATE_LINES:
            with self.subTest(line=line[:40]):
                self.assertTrue(gate_problems(REAL_GATES.replace(line + "\n", "", 1)))
                self.assertTrue(gate_problems(REAL_GATES.replace(line, "# " + line, 1)))


if __name__ == "__main__":
    unittest.main()
