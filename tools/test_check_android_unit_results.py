"""OST-129 — Android JVM birim testi sonuç denetleyicisinin öz-testi (ağsız, cihazsız, Gradle'sız, stdlib).

Girdi sentetik JUnit XML'dir (Gradle `testDebugUnitTest` biçimi); gerçek koşu kanıtı CI'dadır.
Amaç: "0 test koştu" / "bir sınıf düştü" / "bir test atlandı" durumlarının YEŞİL sayılmamasıdır
(Gradle test kaynağı bulunamayınca bile başarıyla biter; bu denetleyici o vakumu kapatır).
"""
import contextlib
import io
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from xml.sax.saxutils import quoteattr

import check_android_unit_results as cau

ROOT = Path(__file__).resolve().parent.parent
PKG = "com.yulalab.ostinato"
CHECKS_YML = ROOT / ".github" / "workflows" / "checks.yml"


def suite_xml(cls, count, *, failures=0, errors=0, skipped=0, attr_tests=None, prefix=PKG):
    """Gradle biçiminde bir <testsuite>: `count` test; ilk `failures` tanesi failure, sonraki `errors` error, sonraki `skipped` skipped."""
    full = f"{prefix}.{cls}" if prefix else cls
    cases = []
    for i in range(count):
        child = ""
        if i < failures:
            child = '<failure message="boom" type="java.lang.AssertionError">trace</failure>'
        elif i < failures + errors:
            child = '<error message="boom" type="java.lang.IllegalStateException">trace</error>'
        elif i < failures + errors + skipped:
            child = "<skipped/>"
        cases.append(f'<testcase name="t{i}" classname={quoteattr(full)} time="0.001">{child}</testcase>')
    tests = count if attr_tests is None else attr_tests
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n'
            f'<testsuite name={quoteattr(full)} tests="{tests}" skipped="{skipped}" failures="{failures}" '
            f'errors="{errors}" timestamp="2026-12-03T20:00:00" hostname="h" time="0.1">'
            f'<properties/>{"".join(cases)}<system-out><![CDATA[]]></system-out><system-err><![CDATA[]]></system-err>'
            f'</testsuite>\n')


def write_good(directory, expected=None):
    for cls, count in (expected or cau.EXPECTED_TESTS).items():
        (directory / f"TEST-{PKG}.{cls}.xml").write_text(suite_xml(cls, count), encoding="utf-8")


def run_cli(*argv):
    out = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
        code = cau.main(list(argv))
    return code, out.getvalue()


class TempDirCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.dir = Path(self._tmp.name)

    def assertRed(self, errors, needle=None):
        self.assertTrue(errors, "kırmızı beklenirdi ama yeşil çıktı (kapı gevşek)")
        if needle:
            self.assertIn(needle, "\n".join(errors))


class PinTest(unittest.TestCase):
    def test_pin_is_exactly_the_fourteen_files_and_193_tests(self):
        self.assertEqual(len(cau.EXPECTED_TESTS), 14)
        self.assertEqual(sum(cau.EXPECTED_TESTS.values()), 193)
        self.assertEqual(cau.EXPECTED_TESTS["PracticeDuplexCaptureTest"], 23)
        self.assertEqual(cau.EXPECTED_TESTS["CaptureClockTest"], 19)
        self.assertEqual(cau.EXPECTED_TESTS["RecordBufferTest"], 2)
        self.assertEqual(cau.EXPECTED_TESTS["RoutedDeviceWatchTest"], 4)
        self.assertEqual(cau.EXPECTED_TESTS["PracticeAudioArbiterTest"], 53)
        self.assertEqual(cau.EXPECTED_TESTS["PracticeAudioArbiterChannelVendorIntegrationTest"], 2)
        self.assertEqual(cau.EXPECTED_TESTS["MidiInputTest"], 22)
        self.assertEqual(cau.EXPECTED_TESTS["BluetoothKeyboardsTest"], 6)
        self.assertEqual(cau.EXPECTED_TESTS["AppVersionChannelTest"], 2)


class ResultsGreenTest(TempDirCase):
    def test_exact_pinned_counts_all_passed_are_accepted(self):
        write_good(self.dir)
        self.assertEqual(cau.check_results(self.dir), [])
        code, out = run_cli("--results-dir", str(self.dir))
        self.assertEqual(code, 0)
        self.assertIn("PASS_ANDROID_UNIT_EVIDENCE", out)
        self.assertIn("tests=193", out)


class ResultsRedTest(TempDirCase):
    def test_missing_directory_is_red_never_green(self):
        self.assertRed(cau.check_results(self.dir / "yok"))
        code, out = run_cli("--results-dir", str(self.dir / "yok"))
        self.assertEqual(code, 2)
        self.assertIn("FAIL_ANDROID_UNIT_EVIDENCE", out)

    def test_zero_reports_is_red(self):
        # Gradle "NO-SOURCE" ile başarıyla biter ve XML üretmez: tam da bu vakum.
        self.assertRed(cau.check_results(self.dir))
        self.assertEqual(run_cli("--results-dir", str(self.dir))[0], 2)

    def test_zero_test_suites_are_red(self):
        for cls in cau.EXPECTED_TESTS:
            (self.dir / f"TEST-{cls}.xml").write_text(suite_xml(cls, 0), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir))
        self.assertEqual(run_cli("--results-dir", str(self.dir))[0], 1)

    def test_a_missing_class_is_red(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.PracticeDuplexCaptureTest.xml").unlink()
        self.assertRed(cau.check_results(self.dir), "PracticeDuplexCaptureTest")

    def test_one_test_fewer_than_pin_is_red(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.AudioCaptureCloseTest.xml").write_text(
            suite_xml("AudioCaptureCloseTest", 20), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "AudioCaptureCloseTest")

    def test_one_test_more_than_pin_is_red_until_the_pin_is_updated(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.AudioCaptureCloseTest.xml").write_text(
            suite_xml("AudioCaptureCloseTest", 22), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "AudioCaptureCloseTest")

    def test_failure_is_red(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.PracticeAudioArbiterTest.xml").write_text(
            suite_xml("PracticeAudioArbiterTest", 53, failures=1), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "PracticeAudioArbiterTest")
        self.assertEqual(run_cli("--results-dir", str(self.dir))[0], 1)

    def test_error_is_red(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.PracticeAudioArbiterTest.xml").write_text(
            suite_xml("PracticeAudioArbiterTest", 53, errors=1), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "PracticeAudioArbiterTest")

    def test_skipped_is_red(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.EngineChannelHandlerOwnershipTest.xml").write_text(
            suite_xml("EngineChannelHandlerOwnershipTest", 6, skipped=1), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "EngineChannelHandlerOwnershipTest")

    def test_lying_suite_attributes_cannot_hide_a_failing_case(self):
        # Üst düzey öznitelikler "0 failure" derken bir testcase içinde <failure> varsa KIRMIZI.
        write_good(self.dir)
        body = suite_xml("PracticeDuplexCaptureTest", 8, failures=1).replace('failures="1"', 'failures="0"')
        (self.dir / f"TEST-{PKG}.PracticeDuplexCaptureTest.xml").write_text(body, encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "PracticeDuplexCaptureTest")

    def test_suite_count_attribute_must_equal_the_testcase_elements(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.PracticeDuplexCaptureTest.xml").write_text(
            suite_xml("PracticeDuplexCaptureTest", 8, attr_tests=9), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "PracticeDuplexCaptureTest")

    def test_malformed_xml_is_red(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.AudioCaptureCloseTest.xml").write_text("<testsuite", encoding="utf-8")
        self.assertRed(cau.check_results(self.dir))
        self.assertEqual(run_cli("--results-dir", str(self.dir))[0], 1)

    def test_class_reported_twice_cannot_double_count_into_the_pin(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.AudioCaptureCloseTest.dup.xml").write_text(
            suite_xml("AudioCaptureCloseTest", 21), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "AudioCaptureCloseTest")

    def test_unpinned_extra_class_is_red(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.NewSurpriseTest.xml").write_text(
            suite_xml("NewSurpriseTest", 1), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "NewSurpriseTest")

    def test_simple_class_name_without_package_cannot_stand_in(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.AudioCaptureCloseTest.xml").write_text(
            suite_xml("AudioCaptureCloseTest", 21, prefix=""), encoding="utf-8")
        self.assertRed(cau.check_results(self.dir), "AudioCaptureCloseTest")

    def test_output_never_echoes_absolute_paths(self):
        write_good(self.dir)
        (self.dir / f"TEST-{PKG}.AudioCaptureCloseTest.xml").write_text("<testsuite", encoding="utf-8")
        _, out = run_cli("--results-dir", str(self.dir))
        self.assertNotIn(str(self.dir), out)

    def test_results_dir_is_required_no_default_location(self):
        with self.assertRaises(SystemExit) as ctx:
            run_cli()
        self.assertNotEqual(ctx.exception.code, 0)


class SourcePinTest(TempDirCase):
    def make_tree(self, expected=None):
        for cls, count in (expected or cau.EXPECTED_TESTS).items():
            body = f"package {PKG}\n\nclass {cls} {{\n" + "".join(
                f"  @Test fun t{i}() {{}}\n" for i in range(count)) + "}\n"
            (self.dir / f"{cls}.kt").write_text(body, encoding="utf-8")

    def test_real_repository_sources_match_the_pin(self):
        self.assertEqual(cau.check_sources(ROOT / cau.TEST_SOURCE_DIR), [])

    def test_synthetic_matching_tree_is_green(self):
        self.make_tree()
        self.assertEqual(cau.check_sources(self.dir), [])

    def test_new_unpinned_test_file_is_red(self):
        self.make_tree()
        (self.dir / "FreshTest.kt").write_text(
            f"package {PKG}\nclass FreshTest {{\n  @Test fun a() {{}}\n}}\n", encoding="utf-8")
        self.assertRed(cau.check_sources(self.dir), "FreshTest")

    def test_added_test_without_pin_update_is_red(self):
        self.make_tree()
        with (self.dir / "PracticeDuplexCaptureTest.kt").open("a", encoding="utf-8") as f:
            f.write("class Tail { @Test fun extra() {} }\n")
        self.assertRed(cau.check_sources(self.dir), "PracticeDuplexCaptureTest")

    def test_fully_qualified_test_annotation_is_counted(self):
        self.make_tree()
        with (self.dir / "PracticeDuplexCaptureTest.kt").open("a", encoding="utf-8") as f:
            f.write("class Tail2 {\n  @org.junit.Test fun extra() {}\n}\n")
        self.assertRed(self.dir and cau.check_sources(self.dir), "PracticeDuplexCaptureTest")

    def test_removed_test_without_pin_update_is_red(self):
        self.make_tree({**cau.EXPECTED_TESTS, "PracticeDuplexCaptureTest": 7})
        self.assertRed(cau.check_sources(self.dir), "PracticeDuplexCaptureTest")

    def test_pinned_file_missing_is_red(self):
        self.make_tree()
        (self.dir / "AudioCaptureCloseTest.kt").unlink()
        self.assertRed(cau.check_sources(self.dir), "AudioCaptureCloseTest")

    def test_ignored_test_is_red(self):
        self.make_tree()
        with (self.dir / "AudioCaptureCloseTest.kt").open("a", encoding="utf-8") as f:
            f.write("// @Ignore\n@Ignore class Hidden\n")
        self.assertRed(cau.check_sources(self.dir), "Ignore")

    def test_file_not_declaring_its_own_class_is_red(self):
        self.make_tree()
        (self.dir / "AudioCaptureCloseTest.kt").write_text(
            f"package {PKG}\nclass SomethingElse {{\n" + "  @Test fun a() {}\n" * 21 + "}\n", encoding="utf-8")
        self.assertRed(cau.check_sources(self.dir), "AudioCaptureCloseTest")

    def test_missing_source_directory_is_red(self):
        self.assertRed(cau.check_sources(self.dir / "yok"))


class WorkflowWiringTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = CHECKS_YML.read_text(encoding="utf-8")

    def test_real_workflow_is_wired(self):
        self.assertEqual(cau.check_workflow(self.text), [])

    def assertRed(self, text, needle=None):
        problems = cau.check_workflow(text)
        self.assertTrue(problems, "kırmızı beklenirdi ama workflow yeşil sayıldı")
        if needle:
            self.assertIn(needle, "\n".join(problems))

    def test_gradle_step_removed_is_red(self):
        self.assertRed(self.text.replace(":app:testDebugUnitTest", ":app:assembleDebug"), "testDebugUnitTest")

    def test_checker_step_removed_is_red(self):
        self.assertRed(self.text.replace("check_android_unit_results.py", "true_placeholder.py"),
                       "check_android_unit_results.py")

    def test_continue_on_error_on_the_gradle_step_is_red(self):
        step = re.search(r"(\n      - name: [^\n]*[Bb]irim[^\n]*\n)", self.text)
        self.assertIsNotNone(step, "birim testi adımı bulunamadı (adı 'birim' içermeli)")
        self.assertRed(self.text.replace(step.group(1), step.group(1) + "        continue-on-error: true\n"),
                       "continue-on-error")

    def test_or_true_on_the_gradle_command_is_red(self):
        self.assertRed(self.text.replace(":app:testDebugUnitTest --console=plain",
                                         ":app:testDebugUnitTest --console=plain || true"), "|| true")

    def test_conditional_skip_on_a_step_is_red(self):
        step = re.search(r"(\n      - name: [^\n]*[Bb]irim[^\n]*\n)", self.text)
        self.assertIsNotNone(step)
        self.assertRed(self.text.replace(step.group(1),
                                         step.group(1) + "        if: ${{ github.event_name == 'push' }}\n"), "if:")

    def test_gradle_step_before_the_bundle_build_is_red(self):
        build = "flutter build appbundle --release -PallowDebugSigning=true"
        self.assertIn(build, self.text)
        # Derleme adımının komutunu silmek, testi "derlemeden önce" konumuna iter.
        self.assertRed(self.text.replace(build, "echo bundle-build-removed"), "appbundle")

    def test_results_dir_follows_the_gradle_build_dir_redirect(self):
        # android/build.gradle.kts kök build dizinini <depo>/build yapar; :app → build/app (appbundle yolu da öyle).
        gradle = (ROOT / "android" / "build.gradle.kts").read_text(encoding="utf-8")
        self.assertIn('.dir("../../build")', gradle)
        self.assertEqual(cau.RESULTS_DIR_IN_CI, "build/app/test-results/testDebugUnitTest")
        self.assertIn("build/app/outputs/bundle/release/app-release.aab", self.text)
        self.assertIn(f"--results-dir {cau.RESULTS_DIR_IN_CI}", self.text)

    def test_reading_the_wrong_results_dir_is_red(self):
        wrong = self.text.replace(f"--results-dir {cau.RESULTS_DIR_IN_CI}",
                                  "--results-dir android/app/build/test-results/testDebugUnitTest")
        self.assertRed(wrong, "--results-dir")

    def test_echo_mentioning_the_task_is_not_a_gradle_call(self):
        self.assertRed(self.text.replace("./gradlew :app:testDebugUnitTest --console=plain",
                                         "echo :app:testDebugUnitTest"), "gerçek")

    def test_step_level_if_as_first_key_is_red(self):
        name = "      - name: Android birim testi sonuç kapısı"
        self.assertIn(name, self.text)
        self.assertRed(self.text.replace(
            name, "      - if: ${{ false }}\n        name: Android birim testi sonuç kapısı"), "if:")

    def test_job_level_continue_on_error_or_if_is_red(self):
        job = "  android-release-build:\n"
        self.assertIn(job, self.text)
        self.assertRed(self.text.replace(job, job + "    continue-on-error: true\n"), "iş düzeyinde")
        self.assertRed(self.text.replace(job, job + "    if: ${{ false }}\n"), "iş düzeyinde")

    def test_error_swallowing_and_task_filtering_variants_are_red(self):
        cmd = "./gradlew :app:testDebugUnitTest --console=plain"
        for suffix in ("; true", "; exit 0", " | cat", " | tee out.txt", " -x test", " --tests Foo",
                       " --exclude-task test", " --dry-run", " --offline"):
            with self.subTest(suffix=suffix):
                self.assertRed(self.text.replace(cmd, cmd + suffix))
        self.assertRed(self.text.replace("cd android\n", "set +e\n          cd android\n"), "set +e")
        name = "      - name: Android JVM birim testleri — Kotlin (OST-129)\n"
        self.assertIn(name, self.text)
        self.assertRed(self.text.replace(name, name + "        shell: bash {0}\n"), "shell")

    def test_only_reordering_the_two_steps_is_red(self):
        # Yalnız SIRA bozulur (adımlar bire bir aynı): checker adımı Gradle adımından önceye taşınır.
        text = self.text
        g = text.index("      - name: Android JVM birim testleri")
        c = text.index("      - name: Android birim testi sonuç kapısı")
        end = text.index("\n  ios-release-build:")
        gradle, checker = text[g:c], text[c:end].rstrip("\n") + "\n\n"
        moved = text[:g] + checker + gradle.rstrip("\n") + "\n" + text[end:]
        self.assertNotEqual(moved, text)
        self.assertRed(moved, "ÖNCE")

    def test_checker_step_before_the_gradle_step_is_red(self):
        a, b = ":app:testDebugUnitTest", "check_android_unit_results.py"
        text = cau._uncomment(self.text)  # YAML yorumları komut değildir; sırayı gerçek adımlardan ölç
        self.assertLess(text.index(a), text.index(b))
        swapped = text.replace(a, "@@A@@").replace(b, a).replace("@@A@@", b)
        self.assertRed(swapped)


class PreResolveWiringTest(unittest.TestCase):
    """OST-267 (+ EK ŞART): ağ yeniden denemesi YALNIZ ayrı ön-çözme adımında; derleme/test komutu SARILMAZ.

    Soru: "yeniden deneme test/derleme kırmızısını yeşile çevirebilir mi?" Yapı gereği hayır: appbundle ve JVM testi
    adımları TEK kez koşar (sarmalayıcı yok); yeniden denenen tek şey salt çözme görevidir (`ciResolveAll`: derleme/test yok).
    """
    STEP_NAME = "      - name: Gradle bağımlılıkları ön-çözme"
    INIT = ROOT / "tools" / "ci_resolve_all.init.gradle.kts"

    @classmethod
    def setUpClass(cls):
        cls.text = CHECKS_YML.read_text(encoding="utf-8")

    def step(self):
        i = self.text.find(self.STEP_NAME)
        self.assertGreaterEqual(i, 0, "ön-çözme adımı yok (adı 'Gradle bağımlılıkları ön-çözme' ile başlamalı)")
        j = self.text.index("\n      - ", i + 10)
        return self.text[i:j + 1]

    def assertRed(self, text, needle):
        problems = cau.check_workflow(text)
        self.assertIn(needle, "\n".join(problems))

    def test_real_workflow_has_pre_resolve_before_the_bundle_build(self):
        step = self.step()
        self.assertIn("python3 tools/ci_net_retry.py --", step)
        self.assertIn("ciResolveAll", step)
        self.assertLess(self.text.index(self.STEP_NAME), self.text.index("flutter build appbundle"))
        self.assertEqual(cau.check_workflow(self.text), [])

    def test_init_script_path_resolves_from_the_android_project_dir(self):
        # Yerel koşuda yakalandı: `-p android` ile `-I` yolu PROJE dizinine göredir (android/tools/… yok → Gradle düşer).
        m = re.search(r"-p android -I (\S+) ciResolveAll", self.step())
        self.assertIsNotNone(m, "ön-çözme adımında `-p android -I <betik> ciResolveAll` yok")
        self.assertTrue((ROOT / "android" / m.group(1)).resolve().is_file(), m.group(1))

    def test_removing_the_pre_resolve_step_is_red(self):
        self.assertRed(self.text.replace(self.step(), ""), "ön-çözme")

    def test_pre_resolve_after_the_bundle_build_is_red(self):
        step = self.step()
        moved = self.text.replace(step, "")
        anchor = "      - name: Rust .so denetimi"
        self.assertIn(anchor, moved)
        self.assertRed(moved.replace(anchor, step + anchor), "ÖNCE")

    def test_retry_wrapper_on_the_build_or_test_command_is_red(self):
        build = "run: flutter build appbundle --release -PallowDebugSigning=true"
        self.assertIn(build, self.text)
        self.assertRed(self.text.replace(build, "run: python3 tools/ci_net_retry.py -- flutter build appbundle --release "
                                                "-PallowDebugSigning=true"), "SARILAMAZ")
        test = "./gradlew :app:testDebugUnitTest --console=plain"
        self.assertRed(self.text.replace(test, "python3 ../tools/ci_net_retry.py -- " + test), "SARILAMAZ")

    def test_pre_resolve_without_retry_or_without_resolve_task_is_red(self):
        step = self.step()
        self.assertRed(self.text.replace(step, step.replace("python3 tools/ci_net_retry.py -- ", "")), "ci_net_retry")
        self.assertRed(self.text.replace(step, step.replace("ciResolveAll", "tasks")), "ciResolveAll")

    def test_pre_resolve_must_not_swallow_errors_or_be_conditional(self):
        step = self.step()
        for bad, needle in ((step.rstrip("\n") + " || true\n", "||"),
                            (step.replace("        run:", "        continue-on-error: true\n        run:", 1), "continue-on-error"),
                            (step.replace("        run:", "        if: ${{ always() }}\n        run:", 1), "if:"),
                            (step.rstrip("\n") + "\n          set +e\n", "set +e")):
            with self.subTest(needle=needle):
                self.assertRed(self.text.replace(step, bad), needle)

    def test_pre_resolve_must_not_build_or_test(self):
        step = self.step()
        self.assertRed(self.text.replace(step, step.rstrip("\n") + "\n          android/gradlew -p android :app:assembleDebug\n"),
                       "derleme/test")

    def test_init_script_resolves_without_leniency_or_error_swallowing(self):
        text = self.INIT.read_text(encoding="utf-8")
        self.assertEqual(cau.check_init_script(text), [])
        self.assertIn("ciResolveAll", text)
        for bad in ("val x = runCatching { 1 }", "try { 1 } catch (e: Exception) { }", "lenientConfiguration",
                    "isLenient = true", "isTransitive = false", 'tasks.named("test").dependsOn("x")',
                    "finalizedBy(tasks.named(\"build\"))", "exec { commandLine(\"./gradlew\") }"):
            with self.subTest(bad=bad):
                self.assertTrue(cau.check_init_script(text + "\n" + bad + "\n"), bad)
        self.assertTrue(cau.check_init_script("// boş"), "ciResolveAll tanımı olmayan betik kırmızı olmalı")

    def test_init_script_requires_all_six_configurations_on_app(self):
        # Hakem bulgusu: yalnız `resolved > 0` ise bir AGP yeniden adlandırması sessizce kapsam kaybettirir.
        text = self.INIT.read_text(encoding="utf-8")
        self.assertIn("check(missing.isEmpty())", text)
        self.assertNotIn("check(resolved > 0)", text)

    def test_init_script_covers_debug_release_and_unit_test_classpaths(self):
        text = self.INIT.read_text(encoding="utf-8")
        for name in ("debugCompileClasspath", "debugRuntimeClasspath", "releaseCompileClasspath",
                     "releaseRuntimeClasspath", "debugUnitTestCompileClasspath", "debugUnitTestRuntimeClasspath"):
            self.assertIn(name, text)


class RunGatesWiringTest(unittest.TestCase):
    def test_run_gates_runs_the_android_and_xctest_checkers(self):
        text = (ROOT / "tools" / "run_gates.sh").read_text(encoding="utf-8")
        for needle in ("check_android_unit_results.py --check-sources --check-workflow",
                       "test_check_android_unit_results.py",
                       "test_ci_net_retry.py",
                       "test_check_native_xctest_result.py"):
            self.assertIn(needle, text, f"run_gates.sh {needle!r} satırını taşımıyor")

    def test_the_xctest_checker_documents_the_waiting_exit_code_and_h1_origin(self):
        text = (ROOT / "tools" / "check_native_xctest_result.py").read_text(encoding="utf-8")
        self.assertIn("EXIT_AWAITING_EVIDENCE = 3", text)
        self.assertIn("KANIT BEKLİYOR", text)
        self.assertIn("H1", text)  # sonuç H1'den argümanla gelir; yokluğu "geçti" sayılmaz

    XCTEST_LINE = ('run_evidence "XCTest H1 sonucu (O2-100)" '
                   "python3 -B tools/check_native_xctest_result.py --latest")

    XCTEST_SELFTEST = "python3 -B -m unittest discover -s tools -p test_check_native_xctest_result.py"

    def xctest_problems(self, text):
        """Denetleyiciyi anan satırlar tam ikidir: `run` ile öz-testi ve bu `run_evidence` satırı."""
        lines = [line for line in text.splitlines() if "check_native_xctest_result" in line]
        if len(lines) == 2 and lines[1] == self.XCTEST_LINE and re.fullmatch(
                r'run "[^"]*" ' + re.escape(self.XCTEST_SELFTEST), lines[0]):
            return []
        return lines or ["satır yok"]

    def test_run_gates_shows_the_xctest_result_as_its_own_evidence_line(self):
        # Kurucu kararı 2026-12-22 (O2-016-GA): H1 sonucu yoksa çıkış 3 = KANIT BEKLİYOR, asla "geçti".
        text = (ROOT / "tools" / "run_gates.sh").read_text(encoding="utf-8")
        self.assertEqual(self.xctest_problems(text), [])
        for bad in ("", "# " + self.XCTEST_LINE, self.XCTEST_LINE + " || true",
                    self.XCTEST_LINE.replace("run_evidence", "run", 1),
                    self.XCTEST_LINE.replace(" --latest", " --result x"),
                    self.XCTEST_LINE + "\n" + self.XCTEST_LINE):
            with self.subTest(bad=bad):
                self.assertTrue(self.xctest_problems(text.replace(self.XCTEST_LINE, bad)))
        for bad in ("python3 -m py_compile tools/test_check_native_xctest_result.py",
                    self.XCTEST_SELFTEST + " || true"):
            with self.subTest(bad=bad):
                self.assertTrue(self.xctest_problems(text.replace(self.XCTEST_SELFTEST, bad)))

    def test_the_xctest_line_waits_without_a_result_and_is_red_on_a_broken_one(self):
        gates = (ROOT / "tools" / "run_gates.sh").read_text(encoding="utf-8")
        helpers = gates[gates.index("fail=0\npending_red=0"):gates.index('\nrun "', gates.index("run_evidence()")) + 1]
        summary = gates[gates.index('if [ "$awaiting" -gt 0 ]'):]
        with tempfile.TemporaryDirectory() as tmp:
            line = f"{self.XCTEST_LINE} --evidence-root '{tmp}'"
            script = ("set -uo pipefail\nSET=py; LIST=0; CI_MODE=1\n_in_set() { return 0; }\n"
                      f"{helpers}{line}\n{summary}")

            def gate():
                done = subprocess.run(["bash", "-c", script], cwd=ROOT, capture_output=True, text=True, timeout=60)
                return done.returncode, done.stdout

            code, out = gate()
            self.assertEqual(code, 0, out)
            self.assertIn("⏳ XCTest H1 sonucu (O2-100) — KANIT BEKLİYOR (yeşil sayılmaz)", out)
            self.assertIn("⏳ 1 kapı KANIT BEKLİYOR", out)
            self.assertNotIn("TÜM KAPILAR YEŞİL", out)
            broken = Path(tmp) / ("a" * 40)
            broken.mkdir()
            (broken / "summary.json").write_text("{", encoding="utf-8")
            code, out = gate()
            self.assertEqual(code, 1, out)
            self.assertIn("⛔ XCTest H1 sonucu (O2-100) BAŞARISIZ", out)


if __name__ == "__main__":
    unittest.main()
