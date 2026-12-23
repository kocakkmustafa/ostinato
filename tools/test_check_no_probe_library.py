"""O2-086: `ostinato_probe` stays out of the packages, and CI really checks the crate `rust/probe`."""
import re
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

from tools.test_size_budget_ci_wiring import code_lines, job_block, step_block

ROOT = Path(__file__).resolve().parent.parent
CHECKS = (ROOT / ".github/workflows/checks.yml").read_text(encoding="utf-8")
DEPENDABOT = (ROOT / ".github/dependabot.yml").read_text(encoding="utf-8")
AAB_NATIVE = "base/lib/arm64-v8a/libostinato_native.so"
IOS_NATIVE = "Frameworks/ostinato_native.framework/ostinato_native"

PACKAGE_STEP = "Test kitaplığı pakette yok (O2-086)"
CRATE_STEP = "cargo fmt, clippy (-D warnings), test — rust/probe (O2-086)"
STEPS = {
    "android-release-build": (PACKAGE_STEP, "flutter build appbundle --release", [
        "        run: python3 tools/check_no_probe_library.py android build/app/outputs/bundle/release/app-release.aab"]),
    "ios-release-build": (PACKAGE_STEP, "flutter build ios --release --no-codesign", [
        "        run: python3 tools/check_no_probe_library.py ios build/ios/iphoneos/Runner.app"]),
    "rust-r0-check": (CRATE_STEP, "rustup toolchain install", [
        "        working-directory: rust/probe",
        "        run: |",
        "          cargo fmt --check",
        "          cargo clippy --locked --all-targets -- -D warnings",
        "          cargo test --locked"]),
}
PROBE_INPUTS = ("'rust/probe/Cargo.lock'", "'rust/probe/Cargo.toml'", "'rust/probe/rust-toolchain.toml'",
                "'rust/probe/src/**/*.rs'")


def check(platform, path):
    return subprocess.run([sys.executable, "tools/check_no_probe_library.py", platform, str(path)], cwd=ROOT,
                          capture_output=True, text=True, timeout=60).returncode


def step_problems(checks):
    out = []
    for job, (name, after, body) in STEPS.items():
        text = job_block(checks, job) or ""
        block = step_block(text, name)
        if block is None or code_lines(block) != [f"      - name: {name}", *body]:
            out.append(f"{job}: step missing or changed")
        elif after not in text or text.index(after) > text.index(block):
            out.append(f"{job}: step before '{after}'")
    return out


def cache_problems(checks):
    """The jobs that build the probe are the ones that run `flutter test`; the release jobs never build it."""
    keys = re.findall(r"^ +key: rust-hook-(?:gates|r0)-.*$", checks, re.M)
    return [k for k in keys if any(p not in k for p in PROBE_INPUTS)] + ([] if len(keys) == 4 else [f"{len(keys)} keys"])


def dependabot_problems(text):
    block = re.search(r'^  - package-ecosystem: "cargo"\n(.*?)(?=^  - |\Z)', text, re.M | re.S)
    lines = code_lines(block.group(1)) if block else []
    wanted = ['      - "/rust"', '      - "/rust/probe"', "        group-by: dependency-name"]
    return [w for w in wanted if w not in lines]


class PackageTest(unittest.TestCase):
    def aab(self, folder, *entries):
        path = Path(folder) / "app.aab"
        with zipfile.ZipFile(path, "w") as package:
            for entry in entries:
                package.writestr(entry, b"x")
        return path

    def app(self, folder, *entries):
        root = Path(folder) / "Runner.app"
        for entry in entries:
            (root / entry).parent.mkdir(parents=True, exist_ok=True)
            (root / entry).write_bytes(b"x")
        return root

    def test_android(self):
        for code, entries in ((0, [AAB_NATIVE]),
                              (1, [AAB_NATIVE, "base/lib/arm64-v8a/libostinato_probe.so"]),
                              (1, [AAB_NATIVE, "base/lib/x86_64/libostinato_probe.so"]),
                              (2, ["base/lib/arm64-v8a/libapp.so"])):
            with self.subTest(entries=entries), tempfile.TemporaryDirectory() as tmp:
                self.assertEqual(check("android", self.aab(tmp, *entries)), code)

    def test_ios(self):
        for code, entries in ((0, [IOS_NATIVE]),
                              (1, [IOS_NATIVE, "Frameworks/ostinato_probe.framework/ostinato_probe"]),
                              (2, ["Runner"])):
            with self.subTest(entries=entries), tempfile.TemporaryDirectory() as tmp:
                self.assertEqual(check("ios", self.app(tmp, *entries)), code)

    def test_unreadable(self):
        with tempfile.TemporaryDirectory() as tmp:
            broken = Path(tmp) / "broken.aab"
            broken.write_bytes(b"not a zip")
            for platform, path in (("android", broken), ("android", Path(tmp) / "none"), ("ios", Path(tmp) / "none"),
                                   ("web", broken)):
                with self.subTest(platform=platform, path=path.name):
                    self.assertEqual(check(platform, path), 2)


class WiringTest(unittest.TestCase):
    def test_real_files(self):
        self.assertEqual(step_problems(CHECKS), [])
        self.assertEqual(cache_problems(CHECKS), [])
        self.assertEqual(dependabot_problems(DEPENDABOT), [])

    def test_the_crate_name_is_the_one_searched_for(self):
        self.assertIn('name = "ostinato_probe"', (ROOT / "rust/probe/Cargo.toml").read_text(encoding="utf-8"))

    def test_changed_steps_are_red(self):
        for job, (name, _, body) in STEPS.items():
            text = job_block(CHECKS, job)
            block = step_block(text, name)
            early = text.replace(block, "").replace("    steps:\n", "    steps:\n" + block, 1)
            for label, changed in (
                ("removed", text.replace(block, "")),
                ("softened", text.replace(block, block.replace(body[-1], body[-1] + " || :"))),
                ("skipped", text.replace(block, block.replace("\n", "\n        if: github.ref == 'x'\n", 1))),
                ("too early", early),
            ):
                with self.subTest(job=job, label=label):
                    self.assertEqual(len(step_problems(CHECKS.replace(text, changed))), 1)

    def test_missing_cache_input_is_red(self):
        for needle in PROBE_INPUTS:
            with self.subTest(needle=needle):
                self.assertEqual(len(cache_problems(CHECKS.replace(needle + ", ", "", 1))), 1)

    def test_dependabot_without_the_probe_is_red(self):
        for needle in ('      - "/rust/probe"\n', "        group-by: dependency-name\n"):
            with self.subTest(needle=needle):
                self.assertEqual(len(dependabot_problems(DEPENDABOT.replace(needle, ""))), 1)


if __name__ == "__main__":
    unittest.main()
