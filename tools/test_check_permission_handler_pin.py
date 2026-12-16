"""check_permission_handler_pin: izin eklentisi tam sabit + Android >=14.1.0 (OST-223)."""

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import check_permission_handler_pin as pin

REPO = Path(__file__).resolve().parent.parent

PUB = "dependencies:\n  flutter:\n    sdk: flutter\n\n  permission_handler: {c}\n"
LOCK = (
    "packages:\n"
    "  permission_handler:\n    dependency: \"direct main\"\n    description:\n"
    "      name: permission_handler\n      sha256: aa\n      url: \"https://pub.dev\"\n"
    "    source: hosted\n    version: \"{ph}\"\n"
    "  permission_handler_android:\n    dependency: transitive\n    description:\n"
    "      name: permission_handler_android\n      sha256: bb\n      url: \"https://pub.dev\"\n"
    "    source: hosted\n    version: \"{an}\"\n"
    "  permission_handler_apple:\n    dependency: transitive\n    description:\n"
    "      name: permission_handler_apple\n      sha256: cc\n      url: \"https://pub.dev\"\n"
    "    source: hosted\n    version: \"{ap}\"\n"
)


def case(c="13.0.2", ph="13.0.2", an="14.2.0", ap="9.5.0"):
    return pin.violations(PUB.format(c=c), LOCK.format(ph=ph, an=an, ap=ap))


class DecisionTest(unittest.TestCase):
    def test_exact_pin_with_new_android_is_green(self):
        self.assertEqual(case(), [])

    def test_android_14_1_0_is_green(self):
        self.assertEqual(case(an="14.1.0"), [])

    def test_old_version_is_red(self):
        out = case(c="12.0.3", ph="12.0.3", an="13.0.1")
        self.assertEqual(len(out), 3, out)

    def test_caret_constraint_is_red(self):
        out = case(c="^13.0.2")
        self.assertTrue(out and "TAM sabit" in out[0], out)

    def test_lock_drifted_to_13_1_0_is_red(self):
        out = case(ph="13.1.0")
        self.assertTrue(any("13.0.2 olmalı" in o for o in out), out)

    def test_old_android_plugin_alone_is_red(self):
        out = case(an="13.0.1")
        self.assertTrue(any("permission_handler_android" in o for o in out), out)

    def test_android_patch_below_floor_is_red(self):
        self.assertTrue(case(an="14.0.9"))

    def test_old_apple_plugin_is_red(self):
        out = case(ap="9.4.8")
        self.assertTrue(any("permission_handler_apple" in o for o in out), out)

    def test_missing_lock_entry_is_unreadable_not_green(self):
        with self.assertRaises(pin.Unreadable):
            pin.violations(PUB.format(c="13.0.2"), "packages:\n")

    def test_missing_pubspec_line_is_unreadable_not_green(self):
        with self.assertRaises(pin.Unreadable):
            pin.violations("name: x\n", LOCK.format(ph="13.0.2", an="14.2.0", ap="9.5.0"))


class MainTest(unittest.TestCase):
    def _run(self, files):
        with tempfile.TemporaryDirectory() as d:
            for name, text in files.items():
                (Path(d) / name).write_text(text, encoding="utf-8")
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                code = pin.main([d])
            return code, buf.getvalue()

    def test_green_exit_0(self):
        code, out = self._run(
            {"pubspec.yaml": PUB.format(c="13.0.2"), "pubspec.lock": LOCK.format(ph="13.0.2", an="14.2.0", ap="9.5.0")}
        )
        self.assertEqual(code, 0, out)
        self.assertIn("PASS_PERMISSION_HANDLER_PIN", out)

    def test_red_exit_1(self):
        code, out = self._run(
            {"pubspec.yaml": PUB.format(c="^12.0.3"), "pubspec.lock": LOCK.format(ph="12.0.3", an="13.0.1", ap="9.5.0")}
        )
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL_PERMISSION_HANDLER_PIN", out)

    def test_missing_files_exit_2(self):
        code, out = self._run({})
        self.assertEqual(code, 2, out)
        self.assertIn("UNREADABLE_PERMISSION_HANDLER_PIN", out)


class RepositoryTest(unittest.TestCase):
    def test_repository_pubspec_and_lock_satisfy_the_gate(self):
        pub = (REPO / "pubspec.yaml").read_text(encoding="utf-8")
        lock = (REPO / "pubspec.lock").read_text(encoding="utf-8")
        self.assertEqual(pin.violations(pub, lock), [])


if __name__ == "__main__":
    unittest.main()
