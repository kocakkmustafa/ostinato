"""OST-211 — H1 integration_test sonuç denetleyicisinin öz-testi (ağsız, cihazsız, stdlib).

Sonuç biçimi: `flutter test --machine` jsonl + `meta.json`. Denetleyici saf `validate_results` + ince CLI.
Bu testler gerçek cihaz koşusu DEĞİL, sentetik olay akışıdır; gerçek biçim ilk H1 sonucuyla doğrulanır.
Mutlak ev yolu desenleri PARÇALARDAN kurulur (kapı kendini yakalamasın).
"""
import contextlib
import copy
import io
import json
import re
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import check_integration_result as cir

ROOT = Path(__file__).resolve().parent.parent
SUITE_A = "integration_test/guitar_course_smoke_test.dart"
SUITE_B = "integration_test/production_main_boot_test.dart"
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
    return {"protocolVersion": version, "runnerVersion": "1.25.0", "pid": 1, "type": "start", "time": 0}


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
        e_final(),
    ]


def good_meta():
    return {"commit": SHA, "dirty": False, "device": {"model": "Pixel 8", "os": "Android 14"},
            "started": "2026-12-03T08:00:00Z", "finished": "2026-12-03T08:05:00Z", "flutter": "3.38.0"}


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

    def test_expected_list_pins_both_required_suites(self):
        self.assertIn(SUITE_A, cir.EXPECTED_SUITES)
        self.assertIn(SUITE_B, cir.EXPECTED_SUITES)
        self.assertGreaterEqual(len(cir.EXPECTED_SUITES), 2)

    def test_every_integration_test_file_is_in_the_expected_list(self):
        on_disk = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "integration_test").glob("*_test.dart"))
        self.assertEqual(sorted(cir.EXPECTED_SUITES), on_disk,
                         "yeni integration_test dosyası listeye eklenmeden yeşil sayılmaz")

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
        for started, finished in (("", "2026-12-03T08:05:00Z"), ("2026-12-03T08:00:00Z", "yesterday"),
                                  ("2026-12-03T08:00:00", "2026-12-03T08:05:00"),
                                  ("2026-12-03T08:10:00Z", "2026-12-03T08:05:00Z"), (None, None)):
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
                self.assertEqual(code, 0, out)
                self.assertIn(NO_RESULT, out)
                self.assertIsNone(re.search(r"\bOK\b|PASS", out.upper()), out)

    def test_latest_audits_the_newest_result_by_finish_time(self):
        old_meta, new_meta = good_meta(), good_meta()
        old_meta["finished"] = "2026-12-03T08:05:00Z"
        new_meta.update(commit=SHA2, started="2026-12-04T08:00:00Z", finished="2026-12-04T08:05:00Z")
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

    def test_sanitize_leaves_other_absolute_paths_for_the_checker_to_reject(self):
        events = good_events()
        events.insert(-1, {"type": "print", "message": _UNIX_ROOT + "x/y", "time": 4})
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
                "--os", "Android 14", "--started", "2026-12-03T08:00:00Z",
                "--finished", "2026-12-03T08:05:00Z", "--flutter-version", "3.38.0"]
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
        self.assertNotRegex(script.lower(), r"udid|serialno|ro\.serialno|idevice_id")

    def test_real_evidence_tree_is_green_or_absent(self):
        code, out = run_cli("--latest")
        self.assertEqual(code, 0, out)
        self.assertTrue("PASS_INTEGRATION_RESULT" in out or NO_RESULT in out, out)


if __name__ == "__main__":
    unittest.main()
