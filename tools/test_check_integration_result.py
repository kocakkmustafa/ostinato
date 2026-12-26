"""OST-211 — H1 integration_test sonuç denetleyicisinin öz-testi (ağsız, cihazsız, stdlib).

Sonuç biçimi: `flutter test --machine` jsonl + `meta.json`. Denetleyici saf `validate_results` + ince CLI.
Bu testler gerçek cihaz koşusu DEĞİL, sentetik olay akışıdır; gerçek biçim ilk H1 sonucuyla doğrulanır.
Mutlak ev yolu desenleri PARÇALARDAN kurulur (kapı kendini yakalamasın).
"""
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
from unittest import mock

import check_integration_result as cir

ROOT = Path(__file__).resolve().parent.parent
SUITE_A = "integration_test/guitar_course_smoke_test.dart"
SUITE_B = "integration_test/production_main_boot_test.dart"
SUITE_C = "integration_test/first_lesson_journey_test.dart"
SHA = "0123456789abcdef0123456789abcdef01234567"
SHA2 = "fedcba9876543210fedcba9876543210fedcba98"

_UNIX_ROOT = "/" + "Us" + "ers" + "/"  # ev dizini kök adı parçalı yazılır
_LINUX_ROOT = "/" + "ho" + "me" + "/"
_WIN_ROOT = "C:" + "\\" + "Us" + "ers" + "\\"
_DASHED = "-" + "Us" + "ers" + "-"
_SECRET = "zzsecretzz"
HOME_RE = re.compile("|".join(re.escape(p) for p in (_UNIX_ROOT, _LINUX_ROOT, _WIN_ROOT, _DASHED, "file://")))
NO_RESULT = "SONUÇ YOK — D-KT1 bekleniyor"


def e_start(version="0.1.1"):
    return {"protocolVersion": version, "runnerVersion": "1.25.0", "type": "start", "time": 0}


def e_suite(sid, path):
    return {"suite": {"id": sid, "platform": "vm", "path": path}, "type": "suite", "time": 1}


def e_test(tid, name, sid, skip=False):
    return {"test": {"id": tid, "name": name, "suiteID": sid, "groupIDs": [],
                     "metadata": {"skip": skip, "skipReason": None}}, "type": "testStart", "time": 2}


def e_done(tid, result="success", skipped=False, hidden=False):
    return {"testID": tid, "result": result, "skipped": skipped, "hidden": hidden, "type": "testDone", "time": 3}


def e_final(success=True):
    return {"success": success, "type": "done", "time": 9}


def good_events():
    return [
        e_start(),
        e_suite(0, SUITE_A),
        e_test(1, "loading " + SUITE_A, 0), e_done(1, hidden=True),
        e_test(2, "the bundle ships exactly the open courses", 0), e_done(2),
        e_suite(1, SUITE_B),
        e_test(3, "loading " + SUITE_B, 1), e_done(3, hidden=True),
        e_test(4, "production main guest boot reaches usable ostinato screen", 1), e_done(4),
        e_suite(2, SUITE_C),
        e_test(5, "loading " + SUITE_C, 2), e_done(5, hidden=True),
        e_test(6, "a new guest reaches the first lesson", 2), e_done(6),
        e_final(),
    ]


def good_meta():
    return {"commit": SHA, "dirty": False, "device": {"model": "Pixel 8", "os": "Android 14"},
            "started": "2026-12-01T08:00:00Z", "finished": "2026-12-01T08:05:00Z", "flutter": "3.38.0"}


def jsonl(events):
    return "\n".join(json.dumps(e) for e in events) + "\n"


def write_result(directory, events, meta):
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "result.jsonl").write_text(jsonl(events), encoding="utf-8")
    (directory / "meta.json").write_text(json.dumps(meta), encoding="utf-8")


def run_cli(*argv):
    out = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
        code = cir.main(list(argv))
    return code, out.getvalue()


class Base(unittest.TestCase):
    def check(self, events=None, meta=None, **kw):
        return cir.validate_results(good_events() if events is None else events,
                                    good_meta() if meta is None else meta, **kw)

    def assertRed(self, errors, msg=None):
        self.assertTrue(errors, msg or "kırmızı beklenirdi ama yeşil çıktı (kapı gevşek)")

    def assertNoEcho(self, errors):
        text = "\n".join(errors)
        self.assertNotIn(_SECRET, text)
        self.assertIsNone(HOME_RE.search(text))


class GreenTest(Base):
    def test_synthetic_green_stream_is_accepted(self):
        self.assertEqual(self.check(), [])

    def test_expected_list_pins_the_required_suites(self):
        self.assertIn(SUITE_A, cir.EXPECTED_SUITES)
        self.assertIn(SUITE_B, cir.EXPECTED_SUITES)
        self.assertIn(SUITE_C, cir.EXPECTED_SUITES)
        self.assertGreaterEqual(len(cir.EXPECTED_SUITES), 3)

    def test_every_integration_test_file_is_in_the_expected_list(self):
        on_disk = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "integration_test").rglob("*_test.dart"))
        self.assertEqual(sorted(cir.EXPECTED_SUITES), on_disk,
                         "yeni integration_test dosyası listeye eklenmeden yeşil sayılmaz")

    def test_every_integration_test_file_also_runs_without_a_device(self):
        """O2-100: `test/integration_host/` her takımı cihazsız koşar; gates-app parçaları `test/` altını alır."""
        for path in sorted((ROOT / "integration_test").rglob("*_test.dart")):
            host = ROOT / "test" / "integration_host" / path.name.replace("_test.dart", "_host_test.dart")
            with self.subTest(suite=path.name):
                self.assertTrue(host.is_file(), "cihazsız eşi yok")
                text = host.read_text(encoding="utf-8")
                self.assertIn(f"integration_test/{path.name}' as suite;", text)
                self.assertRegex(text, r"(?m)^  suite\.main\(")

    def test_known_protocol_minor_versions_are_accepted(self):
        for version in ("0.1.1", "0.9.9", "0.0.1"):
            with self.subTest(version=version):
                events = good_events()
                events[0] = e_start(version)
                self.assertEqual(self.check(events), [])

    def test_matching_expect_commit_is_accepted(self):
        self.assertEqual(self.check(expect_commit=SHA), [])


class StreamRedTest(Base):
    def test_missing_expected_suite_is_red(self):
        events = [e for e in good_events() if e.get("test", {}).get("suiteID") != 1
                  and e.get("suite", {}).get("id") != 1 and e.get("testID") not in (3, 4)]
        self.assertRed(self.check(events))

    def test_suite_with_only_the_hidden_loading_step_is_red(self):
        events = [e for e in good_events() if e.get("testID") != 4 and e.get("test", {}).get("id") != 4]
        self.assertRed(self.check(events))

    def test_failed_and_errored_tests_are_red(self):
        for result in ("failure", "error", "unknown", ""):
            with self.subTest(result=result):
                events = good_events()
                events[5] = e_done(2, result=result)
                self.assertRed(self.check(events))

    def test_hidden_loading_failure_is_red(self):
        events = good_events()
        events[3] = e_done(1, result="error", hidden=True)
        self.assertRed(self.check(events))

    def test_skipped_tests_are_red(self):
        events = good_events()
        events[5] = e_done(2, skipped=True)
        self.assertRed(self.check(events))
        events = good_events()
        events[4] = e_test(2, "the bundle ships exactly the open courses", 0, skip=True)
        self.assertRed(self.check(events))

    def test_error_event_is_red_even_when_done_says_success(self):
        events = good_events()
        events.insert(-1, {"testID": 2, "error": "boom", "stackTrace": "", "isFailure": True,
                           "type": "error", "time": 5})
        self.assertRed(self.check(events))

    def test_missing_or_failed_or_misplaced_done_is_red(self):
        self.assertRed(self.check(good_events()[:-1]), "done yok")
        events = good_events()
        events[-1] = e_final(False)
        self.assertRed(self.check(events), "done success=false")
        events = good_events()
        events[-1] = {"type": "done", "time": 9}
        self.assertRed(self.check(events), "done success alanı yok")
        events = good_events()
        events[-1] = e_final("true")
        self.assertRed(self.check(events), "done success bool değil")
        events = good_events()
        events.append({"type": "print", "message": "late", "time": 10})
        self.assertRed(self.check(events), "done son olay değil")
        self.assertRed(self.check(good_events() + [e_final()]), "çift done")

    def test_zero_visible_tests_is_red(self):
        events = [e_start(), e_suite(0, SUITE_A), e_test(1, "loading " + SUITE_A, 0),
                  e_done(1, hidden=True), e_final()]
        self.assertRed(self.check(events))
        self.assertRed(self.check([e_start(), e_final()]))

    def test_duplicate_test_name_in_one_suite_is_red(self):
        events = good_events()
        events[-1:-1] = [e_test(5, "the bundle ships exactly the open courses", 0), e_done(5)]
        self.assertRed(self.check(events))

    def test_test_without_done_is_red(self):
        events = good_events()
        events[-1:-1] = [e_test(5, "never finishes", 0)]
        self.assertRed(self.check(events))

    def test_done_for_unknown_test_is_red(self):
        events = good_events()
        events[-1:-1] = [e_done(99)]
        self.assertRed(self.check(events))

    def test_unlisted_suite_is_red(self):
        events = good_events()
        events[-1:-1] = [e_suite(2, "integration_test/new_unlisted_test.dart"),
                         e_test(5, "a visible test", 2), e_done(5)]
        self.assertRed(self.check(events))

    def test_suite_path_must_be_exact_not_a_suffix_or_lookalike(self):
        for path in ("other/" + SUITE_A, SUITE_A + ".bak", SUITE_A.upper()):
            with self.subTest(path=path):
                events = good_events()
                events[1] = e_suite(0, path)
                self.assertRed(self.check(events))

    def test_expected_list_must_be_nonempty_unique_and_have_two(self):
        for expected in ((), (SUITE_A,), (SUITE_A, SUITE_A), [SUITE_A, SUITE_B, SUITE_B]):
            with self.subTest(expected=expected):
                self.assertRed(self.check(expected=expected))

    def test_protocol_version_unknown_missing_or_malformed_is_red(self):
        for version in ("1.0.0", "2.3.4", "abc", "", None, 0, "0", ".1"):
            with self.subTest(version=version):
                events = good_events()
                events[0] = e_start(version)
                self.assertRed(self.check(events))
        events = good_events()
        del events[0]["protocolVersion"]
        self.assertRed(self.check(events))
        self.assertRed(self.check(good_events()[1:]), "start olayı yok")

    def test_malformed_event_shapes_are_red_not_crashes(self):
        for events in ("x", None, [1], [[]], [{"type": 5}], [{}]):
            with self.subTest(events=events):
                self.assertRed(cir.validate_results(events, good_meta()))
        events = good_events()
        events[4] = {"type": "testStart", "test": "notadict", "time": 2}
        self.assertRed(self.check(events))


class MetaRedTest(Base):
    def test_commit_must_be_a_full_lowercase_sha(self):
        for commit in ("", "abc1234", "HEAD", SHA.upper(), SHA + "0", SHA[:-1] + "g", None, 5):
            with self.subTest(commit=commit):
                meta = good_meta()
                meta["commit"] = commit
                self.assertRed(self.check(meta=meta))

    def test_commit_mismatch_with_expected_is_red(self):
        self.assertRed(self.check(expect_commit=SHA2))

    def test_dirty_tree_or_non_bool_dirty_is_red(self):
        for dirty in (True, "false", "true", 0, None):
            with self.subTest(dirty=dirty):
                meta = good_meta()
                meta["dirty"] = dirty
                self.assertRed(self.check(meta=meta))
        meta = good_meta()
        del meta["dirty"]
        self.assertRed(self.check(meta=meta))

    def test_device_needs_model_and_os_only(self):
        for field in ("model", "os"):
            for value in ("", "   ", None, 5):
                with self.subTest(field=field, value=value):
                    meta = good_meta()
                    meta["device"][field] = value
                    self.assertRed(self.check(meta=meta))
        meta = good_meta()
        meta["device"] = {}
        self.assertRed(self.check(meta=meta))
        meta = good_meta()
        del meta["device"]
        self.assertRed(self.check(meta=meta))
        meta = good_meta()
        meta["device"] = "Pixel 8"
        self.assertRed(self.check(meta=meta))

    def test_device_identifiers_cannot_hide_in_extra_keys(self):
        for key in ("udid", "serial", "id", "name", "imei", "host"):
            with self.subTest(key=key):
                meta = good_meta()
                meta["device"][key] = "A1B2C3D4"
                self.assertRed(self.check(meta=meta))

    def test_unknown_top_level_meta_keys_are_red(self):
        for key in ("host", "user", "path", "machine", "udid"):
            with self.subTest(key=key):
                meta = good_meta()
                meta[key] = "x"
                self.assertRed(self.check(meta=meta))

    def test_udid_or_serial_shaped_model_and_os_values_are_red(self):
        for value in ("00008110-001A2B3C4D5E6F78", "0123456789abcdef0123456789abcdef01234567",
                      "a1b2c3d4e5f60718a1b2c3d4e5f60718"):
            for field in ("model", "os"):
                with self.subTest(field=field, value=value):
                    meta = good_meta()
                    meta["device"][field] = value
                    self.assertRed(self.check(meta=meta))

    def test_times_must_be_aware_iso_and_ordered(self):
        for started, finished in (("", "2026-12-01T08:05:00Z"), ("2026-12-01T08:00:00Z", "yesterday"),
                                  ("2026-12-01T08:00:00", "2026-12-01T08:05:00"),
                                  ("2026-12-01T08:10:00Z", "2026-12-01T08:05:00Z"), (None, None)):
            with self.subTest(started=started, finished=finished):
                meta = good_meta()
                meta["started"], meta["finished"] = started, finished
                self.assertRed(self.check(meta=meta))

    def test_flutter_version_and_meta_shape(self):
        for value in ("", None, 3):
            with self.subTest(value=value):
                meta = good_meta()
                meta["flutter"] = value
                self.assertRed(self.check(meta=meta))
        for meta in (None, [], "x"):
            with self.subTest(meta=meta):
                self.assertRed(cir.validate_results(good_events(), meta))


class PrivacyTest(Base):
    def _with_print(self, message):
        events = good_events()
        events.insert(-1, {"type": "print", "message": message, "time": 4})
        return events

    def test_home_paths_and_file_urls_anywhere_are_red(self):
        leaks = (_UNIX_ROOT + "x/app/lib", _LINUX_ROOT + "x/app", _WIN_ROOT + "x\\app",
                 "dir " + _DASHED + "x-app", "file:///x/app/test.dart", "see file://host/x")
        for leak in leaks:
            with self.subTest(leak=leak):
                self.assertRed(self.check(self._with_print("log " + leak)))

    def test_absolute_suite_path_is_red(self):
        events = good_events()
        events[1] = e_suite(0, "/srv/build/" + SUITE_A)
        self.assertRed(self.check(events))

    def test_home_path_in_meta_values_is_red(self):
        meta = good_meta()
        meta["flutter"] = "3.38.0 at " + _UNIX_ROOT + "x/flutter"
        self.assertRed(self.check(meta=meta))
        meta = good_meta()
        meta["device"]["model"] = "Pixel " + _LINUX_ROOT + "x"
        self.assertRed(self.check(meta=meta))

    def test_machine_user_and_host_names_as_path_segments_are_red(self):
        with mock.patch.object(cir.getpass, "getuser", return_value="kullaniciadi"), \
                mock.patch.object(cir.socket, "gethostname", return_value="makineadi.local"):
            for leak in ("/mnt/kullaniciadi/app", "tmp-kullaniciadi-x", "C:\\kullaniciadi\\app",
                         "/mnt/makineadi/app"):
                with self.subTest(leak=leak):
                    errors = self.check(self._with_print(leak))
                    self.assertRed(errors)
                    self.assertNotIn("kullaniciadi", "\n".join(errors))
                    self.assertNotIn("makineadi", "\n".join(errors))

    def test_plain_words_equal_to_the_user_name_do_not_false_alarm(self):
        with mock.patch.object(cir.getpass, "getuser", return_value="kullaniciadi"):
            self.assertEqual(self.check(self._with_print("kullaniciadi is just a word here")), [])

    def test_relative_repo_paths_pass(self):
        self.assertEqual(self.check(self._with_print("loaded integration_test/x.dart and lib/app/y.dart")), [])

    def test_errors_never_echo_observed_values(self):
        events = self._with_print(_UNIX_ROOT + _SECRET + "/app " + _SECRET)
        events[5] = e_done(2, result=_SECRET)
        events[4] = e_test(2, _SECRET + " " + _UNIX_ROOT + _SECRET, 0)
        meta = good_meta()
        meta["device"]["model"] = _SECRET + _UNIX_ROOT
        meta["commit"] = _SECRET
        meta["extra_" + _SECRET] = _SECRET
        errors = self.check(events, meta)
        self.assertRed(errors)
        self.assertNoEcho(errors)


class LoaderTest(unittest.TestCase):
    def test_empty_blank_and_garbage_input_raises_input_error(self):
        for text in ("", "\n\n  \n", "not json\n", '{"type":"start"}\n{broken', "[1,2]\n", "7\n", '"s"\n'):
            with self.subTest(text=text[:20]):
                with self.assertRaises(cir.InputError):
                    cir.parse_jsonl(text)

    def test_valid_jsonl_roundtrips_and_tolerates_blank_lines(self):
        events = good_events()
        self.assertEqual(cir.parse_jsonl(jsonl(events) + "\n\n"), events)


class CliTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)

    def test_result_dir_green_is_zero_and_prints_pass(self):
        write_result(self.tmp / SHA, good_events(), good_meta())
        code, out = run_cli("--result", str(self.tmp / SHA))
        self.assertEqual(code, 0, out)
        self.assertIn("PASS_INTEGRATION_RESULT", out)

    def test_result_dir_red_is_one_and_lists_reasons_without_values(self):
        events = good_events()
        events[5] = e_done(2, result=_SECRET)
        write_result(self.tmp / SHA, events, good_meta())
        code, out = run_cli("--result", str(self.tmp / SHA))
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL_INTEGRATION_RESULT", out)
        self.assertNotIn(_SECRET, out)

    def test_expect_commit_flag(self):
        write_result(self.tmp / SHA, good_events(), good_meta())
        self.assertEqual(run_cli("--result", str(self.tmp / SHA), "--expect-commit", SHA)[0], 0)
        self.assertEqual(run_cli("--result", str(self.tmp / SHA), "--expect-commit", SHA2)[0], 1)

    def test_unreadable_empty_or_malformed_input_is_two_never_green(self):
        d = self.tmp / SHA
        self.assertEqual(run_cli("--result", str(d))[0], 2, "klasör yok")
        d.mkdir()
        self.assertEqual(run_cli("--result", str(d))[0], 2, "dosyalar yok")
        write_result(d, good_events(), good_meta())
        (d / "result.jsonl").write_text("", encoding="utf-8")
        self.assertEqual(run_cli("--result", str(d))[0], 2, "boş jsonl")
        (d / "result.jsonl").write_text("{bozuk\n", encoding="utf-8")
        self.assertEqual(run_cli("--result", str(d))[0], 2, "bozuk jsonl")
        write_result(d, good_events(), good_meta())
        (d / "meta.json").write_text("{bozuk", encoding="utf-8")
        self.assertEqual(run_cli("--result", str(d))[0], 2, "bozuk meta")

    def test_each_kind_of_broken_file_stops_with_its_own_message(self):
        """O2-100: bozuk, boş, kesik ve eksik dosya — her biri için bir kırık örnek, ayrı ve değersiz ileti."""
        d = self.tmp / SHA
        good, meta = jsonl(good_events()), json.dumps(good_meta())
        cases = (
            ("result.jsonl", None, "result.jsonl yok"),
            ("result.jsonl", b"", "result.jsonl boş"),
            ("result.jsonl", b" \n\n", "result.jsonl boş"),
            ("result.jsonl", (_SECRET + "\n" + good).encode(), "result.jsonl bozuk"),
            ("result.jsonl", good[:-20].encode(), "result.jsonl bozuk ya da kesilmiş"),
            ("result.jsonl", b"\xff\xfe\x00", "result.jsonl bozuk: UTF-8"),
            ("meta.json", None, "meta.json yok"),
            ("meta.json", b"", "meta.json boş"),
            ("meta.json", (meta[:-1] + _SECRET).encode(), "meta.json bozuk ya da kesilmiş"),
            ("meta.json", meta[:30].encode(), "meta.json bozuk ya da kesilmiş"),
            ("meta.json", b"[" * 200000, "meta.json bozuk ya da kesilmiş"),
        )
        for name, content, needle in cases:
            with self.subTest(name=name, needle=needle, content=(content or b"")[:12]):
                write_result(d, good_events(), good_meta())
                if content is None:
                    (d / name).unlink()
                else:
                    (d / name).write_bytes(content)
                for argv in (("--result", str(d)), ("--latest", "--evidence-root", str(self.tmp))):
                    code, out = run_cli(*argv)
                    self.assertEqual(code, 2, out)
                    self.assertIn(needle, out)
                    self.assertNotIn(_SECRET, out)
                    self.assertNotIn(str(self.tmp), out)
                    self.assertNotIn("PASS", out)

    def test_a_stream_cut_between_two_lines_is_red_and_says_so(self):
        write_result(self.tmp / SHA, good_events()[:-1], good_meta())
        code, out = run_cli("--result", str(self.tmp / SHA))
        self.assertEqual(code, 1, out)
        self.assertIn("kesilmiş", out)

    def test_both_files_missing_names_both(self):
        (self.tmp / SHA).mkdir()
        code, out = run_cli("--latest", "--evidence-root", str(self.tmp))
        self.assertEqual(code, 2, out)
        self.assertIn("result.jsonl yok", out)
        self.assertIn("meta.json yok", out)

    def test_a_result_in_the_wrong_place_is_not_reported_as_no_result(self):
        root = self.tmp / "root"
        root.mkdir()
        (root / "result.jsonl").write_text(jsonl(good_events()), encoding="utf-8")
        code, out = run_cli("--latest", "--evidence-root", str(root))
        self.assertEqual(code, 2, out)
        self.assertIn("yanlış yerde", out)
        self.assertNotIn(NO_RESULT, out)
        plain = self.tmp / "plain"
        plain.write_text("x", encoding="utf-8")
        self.assertEqual(run_cli("--latest", "--evidence-root", str(plain))[0], 2)

    def test_extra_files_in_the_result_folder_are_red(self):
        write_result(self.tmp / SHA, good_events(), good_meta())
        (self.tmp / SHA / "raw.jsonl").write_text("x", encoding="utf-8")
        code, out = run_cli("--result", str(self.tmp / SHA))
        self.assertEqual(code, 1, out)
        self.assertIn("fazladan 1 dosya", out)

    def test_unknown_protocol_major_is_red_via_cli(self):
        events = good_events()
        events[0] = e_start("1.0.0")
        write_result(self.tmp / SHA, events, good_meta())
        self.assertEqual(run_cli("--result", str(self.tmp / SHA))[0], 1)

    def test_latest_without_results_says_no_result_and_never_ok(self):
        for setup in ("missing", "empty", "only_files"):
            root = self.tmp / setup
            if setup != "missing":
                root.mkdir()
            if setup == "only_files":
                (root / "README.md").write_text("not a result dir", encoding="utf-8")
                (root / ".hidden").mkdir()
            with self.subTest(setup=setup):
                code, out = run_cli("--latest", "--evidence-root", str(root))
                self.assertEqual(code, cir.EXIT_NO_RESULT, out)  # 3 = AYRI durum: ne yeşil (0) ne kırmızı (1/2)
                self.assertNotIn(code, (0, 1, 2))
                self.assertIn(NO_RESULT, out)
                self.assertIsNone(re.search(r"\bOK\b|PASS", out.upper()), out)

    def test_latest_audits_the_newest_result_by_finish_time(self):
        old_meta, new_meta = good_meta(), good_meta()
        old_meta.update(started="2026-11-30T08:00:00Z", finished="2026-11-30T08:05:00Z")
        new_meta.update(commit=SHA2, started="2026-12-01T09:00:00Z", finished="2026-12-01T09:05:00Z")
        bad = good_events()
        bad[5] = e_done(2, result="failure")
        # eski yeşil + yeni kırmızı → kırmızı
        write_result(self.tmp / "a" / SHA, good_events(), old_meta)
        write_result(self.tmp / "a" / SHA2, bad, new_meta)
        self.assertEqual(run_cli("--latest", "--evidence-root", str(self.tmp / "a"))[0], 1)
        # eski kırmızı + yeni yeşil → yeşil (en yenisi denetlenir)
        write_result(self.tmp / "b" / SHA, bad, old_meta)
        write_result(self.tmp / "b" / SHA2, good_events(), new_meta)
        code, out = run_cli("--latest", "--evidence-root", str(self.tmp / "b"))
        self.assertEqual(code, 0, out)
        self.assertIn("PASS_INTEGRATION_RESULT", out)

    def test_latest_corrupt_meta_is_audited_first_and_red(self):
        write_result(self.tmp / SHA, good_events(), good_meta())
        newer = self.tmp / SHA2
        write_result(newer, good_events(), good_meta())
        (newer / "meta.json").write_text("{bozuk", encoding="utf-8")
        self.assertNotEqual(run_cli("--latest", "--evidence-root", str(self.tmp))[0], 0)

    def test_latest_folder_name_must_equal_the_meta_commit(self):
        write_result(self.tmp / SHA2, good_events(), good_meta())  # meta SHA, klasör SHA2
        self.assertEqual(run_cli("--latest", "--evidence-root", str(self.tmp))[0], 1)

    def test_sanitize_makes_paths_repo_relative_and_drops_url_fields(self):
        root = self.tmp / "repo"
        root.mkdir()
        events = good_events()
        events[1] = e_suite(0, str(root / SUITE_A))
        events[2] = e_test(1, "loading " + str(root / SUITE_A), 0)
        events[2]["test"]["url"] = "file://" + str(root / SUITE_A)
        events[2]["test"]["root_url"] = "file://" + str(root / "lib/x.dart")
        events[4]["test"]["line"] = 12
        raw = self.tmp / "raw.jsonl"
        out = self.tmp / "clean.jsonl"
        raw.write_text(jsonl(events), encoding="utf-8")
        code, text = run_cli("--sanitize", str(raw), str(out), "--root", str(root))
        self.assertEqual(code, 0, text)
        cleaned = out.read_text(encoding="utf-8")
        self.assertNotIn(str(root), cleaned)
        self.assertNotIn("file://", cleaned)
        self.assertNotIn("root_url", cleaned)
        self.assertEqual(cir.validate_results(cir.parse_jsonl(cleaned), good_meta()), [])
        self.assertNotIn(str(root), text, "sanitize kök değeri yankılamaz")

    def test_free_text_of_the_run_never_reaches_the_hand_over(self):
        events = good_events()
        events[0]["pid"] = 4242
        events[-1:-1] = [
            {"type": "print", "testID": 6, "messageType": "print", "message": _SECRET + " phone 192.168.1.5", "time": 8},
            {"type": "error", "testID": 6, "error": _SECRET, "stackTrace": _UNIX_ROOT + _SECRET, "isFailure": True},
            {"type": "group", "group": {"id": 9, "name": _SECRET}, "time": 8}]
        raw, d = self.tmp / "raw.jsonl", self.tmp / SHA
        raw.write_text(jsonl(events), encoding="utf-8")
        write_result(d, events, good_meta())
        code, text = run_cli("--result", str(d))
        self.assertEqual(code, 1, text)
        self.assertIn("izinli olmayan alan ya da değer", text)
        self.assertNotIn(_SECRET, text)
        self.assertEqual(run_cli("--sanitize", str(raw), str(d / "result.jsonl"), "--root", str(self.tmp))[0], 0)
        cleaned = (d / "result.jsonl").read_text(encoding="utf-8")
        for word in (_SECRET, "192.168", "4242", "stackTrace"):
            self.assertNotIn(word, cleaned)
        code, text = run_cli("--result", str(d))
        self.assertEqual(code, 1, "hata olayı kaldı, kırmızı kalır")
        self.assertNotIn("izinli olmayan alan ya da değer", text)

    def test_kept_fields_cannot_carry_free_text(self):
        for edit in (lambda ev: ev.insert(-1, {"type": _SECRET}), lambda ev: ev[3].update(time=_SECRET),
                     lambda ev: ev[1]["suite"].update(platform=_SECRET + " phone"),
                     lambda ev: ev[0].update(runnerVersion=_SECRET), lambda ev: ev[2]["test"].update(groupIDs=[_SECRET])):
            events = good_events()
            edit(events)
            write_result(self.tmp / SHA, events, good_meta())
            code, text = run_cli("--result", str(self.tmp / SHA))
            self.assertEqual(code, 1, text)
            self.assertIn("izinli olmayan alan ya da değer", text)
            self.assertNotIn(_SECRET, text)

    def test_odd_characters_survive_sanitize_and_hidden_or_deep_json_is_damaged(self):
        events = good_events()
        events[4]["test"]["name"] = "line\u2028separator \ud800 icon@2x.png pkg@1.2.3"
        raw, d = self.tmp / "raw.jsonl", self.tmp / SHA
        raw.write_text("\n".join(json.dumps(e) for e in events), encoding="utf-8")
        write_result(d, events, good_meta())
        self.assertEqual(run_cli("--sanitize", str(raw), str(d / "result.jsonl"), "--root", str(self.tmp))[0], 0)
        code, text = run_cli("--result", str(d))
        self.assertEqual(code, 0, text)
        meta = json.dumps(good_meta())
        for name, content, needle in (
                ("meta.json", '{"commit": "' + _SECRET + '", ' + meta[1:], "iki kez"),
                ("result.jsonl", '{"type": "' + _SECRET + '", ' + jsonl(good_events())[1:], "iki kez"),
                ("meta.json", '{"a":' * 2000 + "1" + "}" * 2000, "derin")):
            with self.subTest(name=name, needle=needle):
                write_result(d, good_events(), good_meta())
                (d / name).write_text(content, encoding="utf-8")
                code, text = run_cli("--result", str(d))
                self.assertEqual(code, 2, text)
                self.assertIn(needle, text)
                self.assertNotIn(_SECRET, text)

    def test_sanitize_leaves_other_absolute_paths_for_the_checker_to_reject(self):
        events = good_events()
        events[4]["test"]["name"] = "reads " + _UNIX_ROOT + "x/y"
        raw = self.tmp / "raw.jsonl"
        out = self.tmp / "clean.jsonl"
        raw.write_text(jsonl(events), encoding="utf-8")
        self.assertEqual(run_cli("--sanitize", str(raw), str(out), "--root", str(self.tmp / "repo"))[0], 0)
        self.assertTrue(cir.validate_results(cir.parse_jsonl(out.read_text(encoding="utf-8")), good_meta()))

    def test_sanitize_bad_input_is_two(self):
        raw = self.tmp / "raw.jsonl"
        raw.write_text("", encoding="utf-8")
        self.assertEqual(run_cli("--sanitize", str(raw), str(self.tmp / "o"), "--root", str(self.tmp))[0], 2)

    def test_emit_meta_writes_a_valid_meta_and_refuses_bad_values(self):
        out = self.tmp / "meta.json"
        args = ["--emit-meta", str(out), "--commit", SHA, "--dirty", "false", "--model", "Pixel 8",
                "--os", "Android 14", "--started", "2026-12-01T08:00:00Z",
                "--finished", "2026-12-01T08:05:00Z", "--flutter-version", "3.38.0"]
        code, text = run_cli(*args)
        self.assertEqual(code, 0, text)
        self.assertEqual(json.loads(out.read_text(encoding="utf-8")), good_meta())
        for field, value in (("--model", "00008110-001A2B3C4D5E6F78"), ("--dirty", "true"),
                             ("--commit", "HEAD"), ("--os", "")):
            bad = list(args)
            bad[bad.index(field) + 1] = value
            target = self.tmp / ("x" + field.strip("-") + ".json")
            bad[1] = str(target)
            with self.subTest(field=field):
                self.assertEqual(run_cli(*bad)[0], 1)
                self.assertFalse(target.exists())


class HardeningTest(Base):
    """Bağımsız gözden geçirenin yeşil geçirdiği girdiler (sıkılaştırma; kapı gevşemedi, daha da sıkı)."""

    def test_testdone_before_teststart_is_red(self):
        events = good_events()
        events[4], events[5] = events[5], events[4]  # testDone(2), testStart(2)'den ÖNCE
        self.assertRed(self.check(events))

    def test_bool_and_non_int_ids_are_red_not_crashes(self):
        for value in (True, "2", 2.0, [2], None):
            with self.subTest(value=value):
                events = good_events()
                events[4]["test"]["id"] = value
                self.assertRed(self.check(events))
                events = good_events()
                events[5]["testID"] = value
                self.assertRed(self.check(events))
        events = good_events()
        events[1]["suite"]["id"] = True
        self.assertRed(self.check(events))
        events = good_events()
        events[4]["test"]["suiteID"] = [0]  # unhashable: çökme DEĞİL kırmızı
        self.assertRed(self.check(events))

    def test_same_suite_path_under_two_ids_is_red(self):
        events = good_events()
        events[-1:-1] = [e_suite(7, SUITE_A), e_test(8, "extra visible test", 7), e_done(8)]
        self.assertRed(self.check(events))

    def test_empty_test_name_is_red(self):
        for name in ("", "   "):
            events = good_events()
            events[4]["test"]["name"] = name
            self.assertRed(self.check(events))

    def test_skip_metadata_must_be_exactly_false_and_null(self):
        for patch in ({"skip": 0}, {"skip": None}, {"skipReason": "later"}, {"skip": "false"}):
            with self.subTest(patch=patch):
                events = good_events()
                events[4]["test"]["metadata"].update(patch)
                self.assertRed(self.check(events))
        events = good_events()
        del events[4]["test"]["metadata"]
        self.assertRed(self.check(events))

    def test_protocol_version_needs_three_ascii_parts_without_leading_zeros(self):
        for version in ("0.1", "00.1.1", "٠.1.1", "0.1.1.1", "0.01.1", " 0.1.1", "0.1.1\n"):
            with self.subTest(version=version):
                events = good_events()
                events[0] = e_start(version)
                self.assertRed(self.check(events))

    def test_more_path_shapes_are_red(self):
        leaks = ("dir " + "\\" + "Us" + "ers" + "\\x\\app", "u%2F" + "Us" + "ers%2Fx", "u%2f" + "ho" + "me%2fx",
                 "FILE:///x/y", "File:/x", "ur" + "／" + "Us" + "ers" + "／x", "see /opt/a/b")
        for leak in leaks:
            with self.subTest(leak=leak):
                self.assertRed(self.check(PrivacyTest._with_print(self, leak)))

    def test_device_model_must_start_with_a_known_family(self):
        for model in ("Pixel 8", "iPhone 15 Pro", "Galaxy S24", "SM-S918B", "iPad Pro 11"):
            with self.subTest(model=model):
                meta = good_meta()
                meta["device"]["model"] = model
                self.assertEqual(self.check(meta=meta), [])
        for model in ("Mustafas-iPhone", "John Smith iPhone", "emulator-5554", "R58M12ABCDE", "My Phone"):
            with self.subTest(model=model):
                meta = good_meta()
                meta["device"]["model"] = model
                self.assertRed(self.check(meta=meta))

    def test_person_name_after_the_family_and_personal_data_in_the_stream_are_red(self):
        for model in ("iPhone Someone", "iPad (Someone)", "Pixel 8 of Someone"):
            with self.subTest(model=model):
                meta = good_meta()
                meta["device"]["model"] = model
                self.assertIn("resmî model adı değil", "\n".join(self.check(meta=meta)))
        for model in ("Pixel Tablet", "OnePlus Nord CE 3", "Motorola Edge 40", "Huawei Mate 20", "Oppo Find X5",
                      "Realme GT 2", "iPad Pro 13-inch (M4)", "iPhone 17 Pro Max", "iPhone SE (3rd generation)"):
            with self.subTest(model=model):
                self.assertEqual(run_cli("--check-device", "--model", model, "--os", "Android 14"), (0, ""))
        self.assertEqual(run_cli("--check-device", "--model", "iPhone Someone", "--os", "iOS 18")[0], 1)
        self.assertEqual(run_cli("--check-device", "--model", "Pixel 8", "--os", "14")[0], 1)
        for leak in (_SECRET + "@example.com", _SECRET + "%40example.com", "id 00008110-001A2B3C4D5E6F78 seen"):
            with self.subTest(leak=leak):
                errors = self.check(PrivacyTest._with_print(self, leak))
                self.assertIn("e-posta adresi ya da cihaz tanıtıcısı", "\n".join(errors))
                self.assertNoEcho(errors)

    def test_device_os_must_have_the_version_shape(self):
        for value in ("Android 14", "iOS 17.5.1", "iPadOS 17", "Android 14 (API 34)"):
            with self.subTest(value=value):
                meta = good_meta()
                meta["device"]["os"] = value
                self.assertEqual(self.check(meta=meta), [])
        for value in ("14", "Android", "Android 14 Mustafa", "Windows 11", "Android 14 (API x)", "ios 17"):
            with self.subTest(value=value):
                meta = good_meta()
                meta["device"]["os"] = value
                self.assertRed(self.check(meta=meta))

    def test_udid_shapes_with_other_separators_are_red(self):
        for value in ("0000.8110.001A.2B3C.4D5E", "00:00:81:10:00:1A:2B:3C:4D:5E:6F:78", "0123456789ABCDEF0123"):
            meta = good_meta()
            meta["device"]["model"] = "Pixel " + value
            with self.subTest(value=value):
                self.assertRed(self.check(meta=meta))

    def test_future_or_ancient_time_is_red_in_file_audit_but_pure_validate_stays_clock_free(self):
        meta = good_meta()
        meta.update(started="2099-01-01T00:00:00Z", finished="2099-01-01T00:05:00Z")
        self.assertEqual(self.check(meta=meta), [])  # saf çekirdek saat bilmez
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp) / SHA
            write_result(d, good_events(), meta)
            code, out = run_cli("--result", str(d))
            self.assertEqual(code, 1, out)
            self.assertIn("zamanı makul değil", out)
            ancient = good_meta()
            ancient.update(started="2001-01-01T00:00:00Z", finished="2001-01-01T00:05:00Z")
            write_result(d, good_events(), ancient)
            self.assertEqual(run_cli("--result", str(d))[0], 1)

    def test_future_dated_result_cannot_shadow_later_real_results(self):
        with tempfile.TemporaryDirectory() as tmp:
            future = good_meta()
            future.update(commit=SHA2, started="2099-01-01T00:00:00Z", finished="2099-01-01T00:05:00Z")
            write_result(Path(tmp) / SHA, good_events(), good_meta())
            write_result(Path(tmp) / SHA2, good_events(), future)
            self.assertEqual(run_cli("--latest", "--evidence-root", tmp)[0], 1, "ileri tarihli sonuç kırmızı")

    def test_failures_name_the_reason_not_just_red(self):
        """assertRed yalnız 'liste boş değil' der; burada neden iletisi sabitlenir (yanlış nedenle kırmızı yakalanır)."""
        cases = (
            ("protokol", lambda ev, m: ev.__setitem__(0, e_start("1.0.0"))),
            ("success olmalı", lambda ev, m: ev.__setitem__(5, e_done(2, result="failure"))),
            ("skipped", lambda ev, m: ev.__setitem__(5, e_done(2, skipped=True))),
            ("done olayı", lambda ev, m: ev.pop()),
            ("dirty", lambda ev, m: m.__setitem__("dirty", True)),
            ("commit", lambda ev, m: m.__setitem__("commit", "abc")),
            ("UDID", lambda ev, m: m["device"].__setitem__("model", "00008110-001A2B3C4D5E6F78")),
            ("mutlak yol", lambda ev, m: ev.insert(-1, {"type": "print", "message": _UNIX_ROOT + "x/y"})),
        )
        for needle, mutate in cases:
            with self.subTest(needle=needle):
                events, meta = good_events(), good_meta()
                mutate(events, meta)
                joined = "\n".join(self.check(events, meta))
                self.assertIn(needle, joined)


class RepoWiringTest(unittest.TestCase):
    def test_run_gates_binds_the_self_test_and_the_latest_audit(self):
        gates = (ROOT / "tools" / "run_gates.sh").read_text(encoding="utf-8")
        self.assertIn("test_check_integration_result.py", gates)
        self.assertIn("check_integration_result.py --latest", gates)
        self.assertNotIn("check_integration_result.py --result", gates)

    def test_h1_script_exists_and_is_free_of_local_paths_and_device_ids(self):
        script = (ROOT / "tools" / "h1_integration_run.sh").read_text(encoding="utf-8")
        self.assertIsNone(HOME_RE.search(script))
        self.assertIn("--emit-meta", script)
        self.assertIn("--sanitize", script)
        self.assertIn("trap cleanup EXIT", script, "yarım koşuda yollu ham çıktı kalmamalı")
        self.assertIn('rm -f "$out/raw.jsonl"', script)
        self.assertIn("set -euo pipefail", script)
        self.assertNotIn("--machine >", script, "ekran çıktısı sonuç dosyası olamaz (pub metni ve yerel adres karışır)")
        self.assertNotRegex(script.lower(), r"udid|serialno|ro\.serialno|idevice_id")

    def test_real_evidence_tree_is_green_or_absent(self):
        code, out = run_cli("--latest")
        self.assertIn(code, (0, cir.EXIT_NO_RESULT), out)
        self.assertEqual("PASS_INTEGRATION_RESULT" in out, code == 0, out)
        self.assertEqual(NO_RESULT in out, code == cir.EXIT_NO_RESULT, out)

    def test_run_gates_shows_no_result_as_its_own_state_never_green(self):
        """Yönetim şartı: "SONUÇ YOK" hiçbir yerde geçti/OK sayılmaz; run_gates özetinde AYRI durum (⏳)."""
        gates = (ROOT / "tools" / "run_gates.sh").read_text(encoding="utf-8")
        start = gates.index("fail=0\npending_red=0")
        end = gates.index('\nrun "', gates.index("run_evidence()")) + 1  # ilk GERÇEK kapı satırından ÖNCE kes
        self.assertLess(end - start, 6000, "yardımcı bölümü kapı listesini içermemeli (gerçek kapı koşmasın)")
        summary = gates[gates.index("if [ \"$awaiting\" -gt 0 ]"):]
        self.assertIn("run_evidence \"integration_test H1 sonucu", gates)

        # git deposu olmayan geçici klasör: bu testin sonucu üzerinde koşulan dala bağlı kalmaz
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        (Path(temp.name) / "tools").mkdir()
        shutil.copy(ROOT / "tools" / "check_release_version.py", Path(temp.name) / "tools")

        def summarize(*steps, candidate="0", head=""):
            env = {k: v for k, v in os.environ.items() if k not in ("GITHUB_REF_NAME", "GITHUB_HEAD_REF", "GITHUB_BASE_REF")}
            env["OSTINATO_RELEASE_CANDIDATE"] = candidate
            env["GITHUB_HEAD_REF"] = head
            script = ("set -uo pipefail\nSET=py; LIST=0; CI_MODE=1\n_in_set() { return 0; }\n"
                      + gates[start:end] + "\n".join(steps) + "\nprintf '\\n'\n" + summary)
            done = subprocess.run(["bash", "-c", script], cwd=temp.name, capture_output=True, text=True, timeout=60, env=env)
            return done.returncode, done.stdout

        code, out = summarize("run_evidence 'kanıtsız' bash -c 'exit 3'")
        self.assertEqual(code, 0, "kanıt bekleyen kapı CI'ı kırmaz")
        self.assertIn("⏳ kanıtsız — KANIT BEKLİYOR", out)
        self.assertIn("⏳ 1 kapı KANIT BEKLİYOR", out)
        self.assertNotIn("TÜM KAPILAR YEŞİL", out, "kanıt beklerken 'tüm kapılar yeşil' denemez")
        self.assertNotIn("✅ kanıtsız", out)
        # O2-116/K8: sürüm adayında aynı eksik dosya kırmızıdır; "okunamadı" (geçersiz değer) da aday sayılır
        for value, head in (("1", ""), ("x", ""), ("0", "release/2.0.0")):
            code, out = summarize("run_evidence 'kanıtsız' bash -c 'exit 3'", candidate=value, head=head)
            self.assertEqual(code, 1, out)
            self.assertIn("⛔ kanıtsız — SÜRÜM ADAYINDA KANIT YOK", out)
        code, out = summarize("run_evidence 'yeşil' true", candidate="1")
        self.assertEqual(code, 0, out)
        code, out = summarize("run_evidence 'yeşil' true")
        self.assertIn("✅ yeşil", out)
        self.assertIn("TÜM KAPILAR YEŞİL", out)
        # çıkış 3 YALNIZ run_evidence kapısında ayrı durumdur; sıradan kapıda başarısızlıktır
        code, out = summarize("run 'sıradan' bash -c 'exit 3'")
        self.assertEqual(code, 1, out)
        self.assertIn("⛔ sıradan BAŞARISIZ", out)
        # run_evidence kapısında gerçek kırmızı (1) hâlâ kırmızı
        code, out = summarize("run_evidence 'kırmızı' bash -c 'exit 1'")
        self.assertEqual(code, 1, out)
        self.assertIn("⛔ kırmızı BAŞARISIZ", out)


class H1ScriptTest(unittest.TestCase):
    """O2-100: `tools/h1_integration_run.sh` sahte `flutter` ile baştan sona koşar (cihazsız, ağsız)."""

    FLUTTER = """#!/bin/sh
echo "$*" >> "$FAKE_LOG"
case "$1" in
  --version) echo '{"frameworkVersion": "3.38.0"}' ;;
  pub) echo "Resolving dependencies..." ;;
  test)
    echo '[{"event":"test.startedProcess","params":{"vmServiceUri":"local"}}]'
    for arg in "$@"; do case "$arg" in json:*) [ ! -f "$FAKE_STREAM" ] || cp "$FAKE_STREAM" "${arg#json:}" ;; esac; done
    exit "$FAKE_EXIT" ;;
esac
"""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo, self.side = Path(tmp.name) / "repo", Path(tmp.name) / "side"
        (self.repo / "tools").mkdir(parents=True)
        (self.side / "bin").mkdir(parents=True)
        for name in ("h1_integration_run.sh", "check_integration_result.py"):
            shutil.copy(ROOT / "tools" / name, self.repo / "tools" / name)
        fake = self.side / "bin" / "flutter"
        fake.write_text(self.FLUTTER, encoding="utf-8")
        fake.chmod(0o755)
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false",
                 "commit", "-qm", "x")
        self.commit = self.git("rev-parse", "HEAD").strip()
        self.out = self.repo / "docs" / "evidence" / "integration" / self.commit

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True, text=True).stdout

    def run_script(self, stream, status=0, model="Pixel 8"):
        if stream is not None:
            (self.side / "stream").write_text(stream, encoding="utf-8")
        env = {**os.environ, "PATH": f"{self.side / 'bin'}{os.pathsep}{os.environ['PATH']}",
               "FAKE_LOG": str(self.side / "log"), "FAKE_STREAM": str(self.side / "stream"), "FAKE_EXIT": str(status)}
        return subprocess.run(["bash", str(self.repo / "tools" / "h1_integration_run.sh"), "device-id-zz", model,
                               "Android 14"], cwd=self.side, env=env, capture_output=True, text=True, timeout=60)

    def test_a_green_run_leaves_exactly_the_two_checked_files(self):
        events = good_events()
        events[1] = e_suite(0, str(self.repo.resolve() / SUITE_A))
        done = self.run_script(jsonl(events))
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(sorted(p.name for p in self.out.iterdir()), ["meta.json", "result.jsonl"])
        for path in self.out.iterdir():
            self.assertNotIn("device-id-zz", path.read_text(encoding="utf-8"))
            self.assertNotIn("startedProcess", path.read_text(encoding="utf-8"))
        log = (self.side / "log").read_text(encoding="utf-8")
        self.assertIn("pub get --enforce-lockfile", log)
        self.assertIn("--dart-define=MOTION_SUPABASE_URL=http://127.0.0.1:9 ", log)

    def test_missing_empty_damaged_or_cut_stream_stops_and_leaves_nothing(self):
        for stream, needle in ((None, "raw.jsonl yok"), ("", "raw.jsonl boş"), ("not json\n", "raw.jsonl bozuk"),
                               (jsonl(good_events())[:-20], "raw.jsonl bozuk ya da kesilmiş")):
            with self.subTest(needle=needle):
                done = self.run_script(stream)
                self.assertEqual(done.returncode, 67, done.stdout + done.stderr)
                self.assertIn(needle, done.stdout)
                self.assertIn("teslim edilecek sonuç YOK", done.stderr)
                self.assertFalse(self.out.exists())

    def test_a_stream_that_ends_early_is_red_even_if_the_run_said_ok(self):
        done = self.run_script(jsonl(good_events()[:-1]))
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        self.assertIn("kesilmiş", done.stdout)
        self.assertIn("commit'leme", done.stderr)

    def test_a_failed_run_keeps_its_exit_code_and_a_bad_model_leaves_nothing(self):
        self.assertEqual(self.run_script(jsonl(good_events()), model="Someones phone").returncode, 64)
        self.assertFalse((self.side / "log").exists(), "yanlış model koşudan ÖNCE durdurur")
        failed = self.run_script(jsonl(good_events()), status=9)
        self.assertEqual(failed.returncode, 9)
        self.assertIn("koşu komutu başarısız", failed.stderr)
        self.assertFalse(self.out.exists(), "başarısız koşu yeşil denetlenen klasör bırakamaz")
        self.assertEqual(self.run_script(jsonl(good_events()[:-1])).returncode, 1)
        again = self.run_script(jsonl(good_events()))
        self.assertEqual(again.returncode, 66, again.stderr)
        self.assertIn("önce onu sil", again.stderr)
        shutil.rmtree(self.out)
        self.assertEqual(self.run_script(jsonl(good_events())).returncode, 0)

    def test_the_other_hand_over_does_not_make_the_tree_dirty_but_a_code_change_does(self):
        other = self.repo / "docs" / "evidence" / "xctest" / self.commit
        other.mkdir(parents=True)
        (other / "summary.json").write_text("{}", encoding="utf-8")
        self.assertEqual(self.run_script(jsonl(good_events())).returncode, 0)
        shutil.rmtree(self.out)
        (self.repo / "docs" / "evidence" / "note.txt").write_text("x", encoding="utf-8")
        self.assertEqual(self.run_script(jsonl(good_events())).returncode, 65)


if __name__ == "__main__":
    unittest.main()
