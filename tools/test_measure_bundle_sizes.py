"""OST-127 ölçüm çıkarıcısı: sözleşme testleri (sentetik AAB/Runner.app, derleme YOK).

AAB için sıkışık bayt = zip `compress_size` (unzip -v ile aynı sayı); iOS için görünür bayt =
`find -type f` ile aynı: düz dosya baytları toplamı, sembolik bağlar sayılmaz.
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

from tools import check_licenses
from tools import check_size_budget as csb
from tools import measure_bundle_sizes as mbs

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "tools" / "measure_bundle_sizes.py"
REAL_BASELINE = ROOT / "tools" / "size_baseline.v1.json"

ARM64 = "base/lib/arm64-v8a/"
L10N = "base/assets/flutter_assets/assets/l10n/"
MODEL = "base/assets/flutter_assets/assets/models/pose_landmarker_full.v1.task"


def payload(seed, size):
    return (str(seed).encode() * (size // len(str(seed)) + 1))[:size]


ENTRIES = {
    ARM64 + "libapp.so": payload("app", 5000),
    ARM64 + "libflutter.so": payload("flutter", 7000),
    ARM64 + "libostinato_native.so": payload("native", 3000),
    ARM64 + "libmediapipe_tasks_vision_jni.so": payload("mediapipe", 9000),
    L10N + "en.json": payload("en", 4000),
    L10N + "tr.json": payload("tr", 4500),
    MODEL: payload("model", 11000),
    # sayılmaması gerekenler
    "base/lib/armeabi-v7a/libapp.so": payload("other-abi", 6000),
    "base/assets/flutter_assets/assets/content/guitar_journey.v1.json": payload("g", 8000),
    L10N + "README.txt": payload("not-json", 1000),
}


def make_aab(directory, entries=None, name="app-release.aab"):
    entries = ENTRIES if entries is None else entries
    path = Path(directory) / name
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for entry, data in entries.items():
            z.writestr(entry, data)
    return path


def compressed(path, entry):
    with zipfile.ZipFile(path) as z:
        return z.getinfo(entry).compress_size


def make_app(directory, skip_framework=False):
    app = Path(directory) / "Runner.app"
    (app / "Frameworks" / "Flutter.framework").mkdir(parents=True)
    (app / "Runner").write_bytes(b"r" * 1000)
    (app / "Info.plist").write_bytes(b"p" * 200)
    (app / "Frameworks" / "Flutter.framework" / "Flutter").write_bytes(b"f" * 5000)
    if not skip_framework:
        fw = app / "Frameworks" / "ostinato_native.framework"
        fw.mkdir()
        (fw / "ostinato_native").write_bytes(b"n" * 700)
        (fw / "Info.plist").write_bytes(b"i" * 50)
    # Sembolik bağ sayılmaz (find -type f gibi).
    os.symlink(app / "Runner", app / "RunnerLink")
    return app


class AabTest(unittest.TestCase):
    def test_rows_are_the_compressed_sizes_of_the_right_entries(self):
        with tempfile.TemporaryDirectory() as tmp:
            aab = make_aab(tmp)
            result = mbs.measure_aab(str(aab))
            rows = result["rows"]
            self.assertEqual(result["schema"], 1)
            self.assertEqual(result["platform"], "android")
            self.assertEqual(rows["android.aab_total"], aab.stat().st_size)
            self.assertEqual(rows["android.libapp_arm64"], compressed(aab, ARM64 + "libapp.so"))
            self.assertEqual(rows["android.libflutter_arm64"], compressed(aab, ARM64 + "libflutter.so"))
            self.assertEqual(
                rows["android.libostinato_native_arm64"],
                compressed(aab, ARM64 + "libostinato_native.so"))
            self.assertEqual(
                rows["android.l10n_total"],
                compressed(aab, L10N + "en.json") + compressed(aab, L10N + "tr.json"))
            self.assertEqual(
                rows["android.pose_camera_stack"],
                compressed(aab, ARM64 + "libmediapipe_tasks_vision_jni.so") + compressed(aab, MODEL))

    def test_other_abis_and_non_catalog_files_are_not_counted(self):
        with tempfile.TemporaryDirectory() as tmp:
            more = dict(ENTRIES)
            more["base/lib/armeabi-v7a/libapp.so"] = payload("huge", 90000)
            more[L10N + "README.txt"] = payload("huge", 90000)
            a = mbs.measure_aab(str(make_aab(tmp, more, "b.aab")))["rows"]
            b = mbs.measure_aab(str(make_aab(tmp, ENTRIES, "c.aab")))["rows"]
            for key in ("android.libapp_arm64", "android.l10n_total"):
                self.assertEqual(a[key], b[key])

    def test_a_missing_required_entry_is_unreadable(self):
        for entry in (
            ARM64 + "libapp.so", ARM64 + "libflutter.so", ARM64 + "libostinato_native.so",
            ARM64 + "libmediapipe_tasks_vision_jni.so", MODEL, L10N + "en.json",
        ):
            with self.subTest(entry=entry):
                with tempfile.TemporaryDirectory() as tmp:
                    entries = {k: v for k, v in ENTRIES.items()
                               if k != entry and not (entry == L10N + "en.json" and k.startswith(L10N))}
                    aab = make_aab(tmp, entries)
                    with self.assertRaises(mbs.Unreadable):
                        mbs.measure_aab(str(aab))

    def test_missing_file_or_not_a_zip_is_unreadable(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(mbs.Unreadable):
                mbs.measure_aab(str(Path(tmp) / "yok.aab"))
            junk = Path(tmp) / "junk.aab"
            junk.write_bytes(b"not a zip at all")
            with self.assertRaises(mbs.Unreadable):
                mbs.measure_aab(str(junk))

    def test_row_ids_match_the_real_baseline_ci_rows(self):
        data = json.loads(REAL_BASELINE.read_text())
        expected = {r["id"] for r in data["rows"]
                    if r["platform"] == "android" and r["measured_in"] == "ci"}
        with tempfile.TemporaryDirectory() as tmp:
            rows = mbs.measure_aab(str(make_aab(tmp)))["rows"]
        self.assertEqual(set(rows), expected)

    def test_the_measurement_feeds_the_checker(self):
        data = json.loads(REAL_BASELINE.read_text())
        with tempfile.TemporaryDirectory() as tmp:
            measurement = mbs.measure_aab(str(make_aab(tmp)))
        problems, _ = csb.evaluate(data, measurement)
        # Küçük sentetik AAB tavanların altında → temiz; ama biçim kapıyı besliyor.
        self.assertEqual(problems, [])


class IosTest(unittest.TestCase):
    def test_rows_are_apparent_bytes_of_regular_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = make_app(tmp)
            result = mbs.measure_ios_app(str(app))
            self.assertEqual(result["schema"], 1)
            self.assertEqual(result["platform"], "ios")
            self.assertEqual(result["rows"]["ios.runner_app_total"], 1000 + 200 + 5000 + 700 + 50)
            self.assertEqual(result["rows"]["ios.ostinato_native_framework"], 700 + 50)

    def test_missing_app_or_framework_is_unreadable(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(mbs.Unreadable):
                mbs.measure_ios_app(str(Path(tmp) / "Yok.app"))
        with tempfile.TemporaryDirectory() as tmp:
            app = make_app(tmp, skip_framework=True)
            with self.assertRaises(mbs.Unreadable):
                mbs.measure_ios_app(str(app))

    def test_unreadable_subdirectory_is_unreadable_not_a_small_number(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = make_app(tmp)
            locked = app / "Frameworks" / "Flutter.framework"
            os.chmod(locked, 0)
            try:
                if os.access(locked, os.R_OK | os.X_OK):
                    self.skipTest("izin kısıtı bu ortamda uygulanamıyor (örn. root)")
                with self.assertRaises(mbs.Unreadable):
                    mbs.measure_ios_app(str(app))
            finally:
                os.chmod(locked, 0o755)

    def test_row_ids_match_the_real_baseline_ci_rows(self):
        data = json.loads(REAL_BASELINE.read_text())
        expected = {r["id"] for r in data["rows"]
                    if r["platform"] == "ios" and r["measured_in"] == "ci"}
        with tempfile.TemporaryDirectory() as tmp:
            rows = mbs.measure_ios_app(str(make_app(tmp)))["rows"]
        self.assertEqual(set(rows), expected)


class CommandLineTest(unittest.TestCase):
    def run_cli(self, *args):
        return subprocess.run([sys.executable, "-B", str(SCRIPT), *args],
                              capture_output=True, text=True, timeout=120)

    def test_android_writes_the_measurement_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            aab = make_aab(tmp)
            out = Path(tmp) / "m.json"
            result = self.run_cli("android", str(aab), "--out", str(out))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(json.loads(out.read_text()), mbs.measure_aab(str(aab)))

    def test_ios_writes_the_measurement_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = make_app(tmp)
            out = Path(tmp) / "m.json"
            result = self.run_cli("ios", str(app), "--out", str(out))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(json.loads(out.read_text()), mbs.measure_ios_app(str(app)))

    def test_unreadable_input_exits_two_without_leaking_the_path(self):
        with tempfile.TemporaryDirectory() as tmp:
            missing = str(Path(tmp) / "yok.aab")
            out = Path(tmp) / "m.json"
            result = self.run_cli("android", missing, "--out", str(out))
            self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
            text = result.stdout + result.stderr
            self.assertNotIn(tmp, text)
            # Kalıp burada YAZILMAZ: depodaki yerel yol kapısının kendi kalıbı kullanılır.
            self.assertIsNone(check_licenses.LOCAL_PATH_RE.search(text), text)
            self.assertFalse(out.exists(), "ölçüm okunamadıysa çıktı dosyası yazılmaz")


if __name__ == "__main__":
    unittest.main()
