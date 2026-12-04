"""OST-127 boyut bütçesi kapısı: sözleşme testleri (sentetik girdiler, derleme YOK).

Kural (H-36 + ek 1): toplam satırlar T1×1,10; bugün aşan toplam satır `exceptions[]`
kaydıyla (bilet + gerekçe + tarih, tavan = bugünkü T2, +%0, yalnız iner) taşınır;
bileşen satırları T2×1,10; donuk satırlar (l10n, poz/kamera) T2×1,00; kayıtsız tavan
artışı KIRMIZI. Ölçüm yok/bozuk/boş = çıkış 2 (yeşil sayılmaz).
"""
import copy
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tools import check_licenses
from tools import check_size_budget as csb

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "tools" / "check_size_budget.py"
REAL_BASELINE = ROOT / "tools" / "size_baseline.v1.json"


def row(rid, kind, rule, t1, t2, ceiling, platform="android", measured_in="ci"):
    return {
        "id": rid, "platform": platform, "measured_in": measured_in,
        "kind": kind, "rule": rule, "t1_bytes": t1, "t2_bytes": t2,
        "ceiling_bytes": ceiling,
    }


def baseline():
    """Sentetik taban: her tür + aşan satır (istisnalı) + yerel satır + iOS satırı."""
    return {
        "schema": 1,
        "rows": [
            row("a.total", "total", "t1x1.10", 1000, 1050, 1100),
            row("a.over", "total", "t1x1.10", 1000, 1200, 1100),
            row("a.comp", "component", "t2x1.10", None, 200, 220),
            row("a.frozen", "frozen", "t2x1.00", None, 500, 500),
            row("a.local", "total", "t1x1.10", 2000, 2100, 2200, measured_in="local"),
            row("i.total", "total", "t1x1.10", 3000, 3100, 3300, platform="ios"),
        ],
        "exceptions": [
            {"row": "a.over", "ticket": "OST-1", "reason": "x" * 25,
             "date": "2026-12-03", "ceiling_bytes": 1200},
        ],
    }


def measurement(platform="android", **rows):
    base = {"a.total": 1000, "a.over": 1150, "a.comp": 200, "a.frozen": 500}
    base.update(rows)
    return {"schema": 1, "platform": platform, "rows": base}


def codes(problems):
    return [p.split(":", 1)[0] for p in problems]


class RuleCeilingTest(unittest.TestCase):
    def test_total_rule_is_t1_times_1_10_rounded_up(self):
        self.assertEqual(csb.rule_ceiling(row("x", "total", "t1x1.10", 109579196, 1, 0)), 120537116)
        self.assertEqual(csb.rule_ceiling(row("x", "total", "t1x1.10", 30790719, 1, 0)), 33869791)

    def test_component_rule_is_t2_times_1_10_rounded_up(self):
        self.assertEqual(csb.rule_ceiling(row("x", "component", "t2x1.10", None, 5343139, 0)), 5877453)
        self.assertEqual(csb.rule_ceiling(row("x", "component", "t2x1.10", None, 229234, 0)), 252158)

    def test_frozen_rule_is_exactly_t2(self):
        self.assertEqual(csb.rule_ceiling(row("x", "frozen", "t2x1.00", None, 7437110, 0)), 7437110)


class ValidateBaselineTest(unittest.TestCase):
    def test_clean_synthetic_baseline_is_clean(self):
        self.assertEqual(csb.validate_baseline(baseline()), [])

    def test_the_real_baseline_is_clean_and_complete(self):
        data = json.loads(REAL_BASELINE.read_text())
        self.assertEqual(csb.validate_baseline(data), [])
        ids = {r["id"] for r in data["rows"]}
        for needed in (
            "android.aab_total", "android.libapp_arm64", "android.libflutter_arm64",
            "android.libostinato_native_arm64", "android.l10n_total",
            "android.pose_camera_stack", "ios.runner_app_total",
            "ios.ostinato_native_framework",
        ):
            self.assertIn(needed, ids)
        kinds = {r["id"]: r["kind"] for r in data["rows"]}
        # H-36: l10n ve poz/kamera yığını donuk (+%0); toplamlar T1 tabanlı.
        self.assertEqual(kinds["android.l10n_total"], "frozen")
        self.assertEqual(kinds["android.pose_camera_stack"], "frozen")
        self.assertEqual(kinds["android.aab_total"], "total")
        self.assertEqual(kinds["ios.runner_app_total"], "total")

    def test_the_real_baseline_needs_no_exception_after_compact_l10n(self):
        # H-36 istisnası yalnız iOS Runner.app aşarken vardı; H-48 kompakt katalog
        # biçimi sonrası CI ölçümü (85197184) kural tavanının (T1×1,10) altındadır,
        # bu yüzden kayıt silindi. Yeni aşan satır çıkarsa istisna elle yazılmaz,
        # Orchestration'a gidilir (Yönetim 23:12 şart 3).
        data = json.loads(REAL_BASELINE.read_text())
        self.assertEqual(data["exceptions"], [])
        row = next(r for r in data["rows"] if r["id"] == "ios.runner_app_total")
        self.assertEqual(row["t2_bytes"], 85197184)
        self.assertLessEqual(row["t2_bytes"], csb.rule_ceiling(row))
        l10n = next(r for r in data["rows"] if r["id"] == "android.l10n_total")
        # H-53 md.7: OST-077 PR-2 validUntil (+472 bayt; koşu 47258697199 / iş 144792460211)
        self.assertEqual((l10n["t2_bytes"], l10n["ceiling_bytes"]), (7373391, 7373391))
        self.assertLess(l10n["ceiling_bytes"], 7426548)  # #273 öncesi ana dal tabanından düşük

    def test_hand_edited_ceiling_is_refused(self):
        bad = baseline()
        bad["rows"][0]["ceiling_bytes"] = 9999
        self.assertIn("CEILING_MISMATCH", codes(csb.validate_baseline(bad)))

    def test_duplicate_row_id_is_refused(self):
        bad = baseline()
        bad["rows"].append(copy.deepcopy(bad["rows"][0]))
        self.assertIn("DUPLICATE_ROW", codes(csb.validate_baseline(bad)))

    def test_unknown_kind_or_rule_is_refused(self):
        bad = baseline()
        bad["rows"][0]["kind"] = "huge"
        bad["rows"][1]["rule"] = "t2x9.99"
        result = codes(csb.validate_baseline(bad))
        self.assertIn("BAD_KIND", result)
        self.assertIn("BAD_RULE", result)

    def test_kind_and_rule_must_agree(self):
        # Donuk satırı "bileşen" kuralına çevirmek tavanı gevşetir.
        bad = baseline()
        bad["rows"][3]["rule"] = "t2x1.10"
        bad["rows"][3]["ceiling_bytes"] = 550
        self.assertIn("KIND_RULE", codes(csb.validate_baseline(bad)))

    def test_missing_or_bad_row_field_is_refused(self):
        bad = baseline()
        del bad["rows"][0]["t2_bytes"]
        bad["rows"][2]["t2_bytes"] = True  # bool int sayılmaz
        bad["rows"][3]["t2_bytes"] = -5
        result = codes(csb.validate_baseline(bad))
        self.assertGreaterEqual(result.count("ROW_FIELD"), 3)

    def test_bad_schema_or_empty_rows_is_refused(self):
        self.assertIn("SCHEMA", codes(csb.validate_baseline({"schema": 2, "rows": [], "exceptions": []})))
        self.assertIn("SCHEMA", codes(csb.validate_baseline({"schema": 1, "rows": [], "exceptions": []})))
        self.assertIn("SCHEMA", codes(csb.validate_baseline([])))

    def test_exception_needs_ticket_reason_and_real_date(self):
        for field, value in (("ticket", ""), ("reason", "kısa"), ("date", "dün"), ("date", "2026-13-40")):
            with self.subTest(field=field, value=value):
                bad = baseline()
                bad["exceptions"][0][field] = value
                self.assertIn("EXC_FIELD", codes(csb.validate_baseline(bad)))
        bad = baseline()
        del bad["exceptions"][0]["ticket"]
        self.assertIn("EXC_FIELD", codes(csb.validate_baseline(bad)))

    def test_exception_for_unknown_row_or_component_is_refused(self):
        bad = baseline()
        bad["exceptions"][0]["row"] = "nope"
        self.assertIn("EXC_UNKNOWN_ROW", codes(csb.validate_baseline(bad)))
        bad = baseline()
        bad["exceptions"].append({"row": "a.comp", "ticket": "OST-1", "reason": "y" * 25,
                                  "date": "2026-12-03", "ceiling_bytes": 230})
        self.assertIn("EXC_KIND", codes(csb.validate_baseline(bad)))

    def test_exception_ceiling_cannot_exceed_todays_t2(self):
        bad = baseline()
        bad["exceptions"][0]["ceiling_bytes"] = 1201  # t2 = 1200
        self.assertIn("EXC_ABOVE_T2", codes(csb.validate_baseline(bad)))

    def test_unneeded_exception_is_refused(self):
        bad = baseline()
        bad["exceptions"].append({"row": "a.total", "ticket": "OST-1", "reason": "z" * 25,
                                  "date": "2026-12-03", "ceiling_bytes": 1050})
        self.assertIn("EXC_UNNEEDED", codes(csb.validate_baseline(bad)))

    def test_two_exceptions_for_one_row_are_refused(self):
        bad = baseline()
        bad["exceptions"].append(copy.deepcopy(bad["exceptions"][0]))
        self.assertIn("EXC_DUPLICATE", codes(csb.validate_baseline(bad)))

    def test_over_t2_row_without_exception_is_just_a_lower_ceiling_not_an_error(self):
        # Kural tavanı T2'nin altında kalabilir; istisna yoksa ölçüm aşarsa kırmızı olur.
        data = baseline()
        data["exceptions"] = []
        self.assertEqual(csb.validate_baseline(data), [])


class EvaluateTest(unittest.TestCase):
    def test_all_under_ceiling_is_green(self):
        problems, _ = csb.evaluate(baseline(), measurement())
        self.assertEqual(problems, [])

    def test_total_over_rule_ceiling_without_exception_is_red(self):
        problems, _ = csb.evaluate(baseline(), measurement(**{"a.total": 1101}))
        self.assertIn("EXCEEDS", codes(problems))
        self.assertTrue(any("a.total" in p for p in problems))

    def test_exception_row_may_sit_between_rule_and_exception_ceiling(self):
        problems, _ = csb.evaluate(baseline(), measurement(**{"a.over": 1200}))
        self.assertEqual(problems, [])

    def test_exception_ceiling_is_a_hard_limit(self):
        problems, _ = csb.evaluate(baseline(), measurement(**{"a.over": 1201}))
        self.assertIn("EXCEEDS", codes(problems))

    def test_component_and_frozen_limits(self):
        self.assertEqual(csb.evaluate(baseline(), measurement(**{"a.comp": 220}))[0], [])
        self.assertIn("EXCEEDS", codes(csb.evaluate(baseline(), measurement(**{"a.comp": 221}))[0]))
        self.assertEqual(csb.evaluate(baseline(), measurement(**{"a.frozen": 500}))[0], [])
        self.assertIn("EXCEEDS", codes(csb.evaluate(baseline(), measurement(**{"a.frozen": 501}))[0]))

    def test_missing_measurement_row_is_red(self):
        m = measurement()
        del m["rows"]["a.comp"]
        problems, _ = csb.evaluate(baseline(), m)
        self.assertIn("MISSING_ROW", codes(problems))

    def test_new_component_without_a_baseline_record_is_red(self):
        problems, _ = csb.evaluate(baseline(), measurement(**{"a.brand_new": 10}))
        self.assertIn("UNKNOWN_ROW", codes(problems))

    def test_local_rows_are_not_evaluated_in_ci(self):
        # a.local ölçümde yok → sorun değil; ölçümde çok büyük de gelse CI bunu okumaz.
        self.assertEqual(csb.evaluate(baseline(), measurement())[0], [])
        problems, _ = csb.evaluate(baseline(), measurement(**{"a.local": 10**9}))
        self.assertEqual(problems, [])

    def test_only_the_measured_platform_is_required(self):
        m = {"schema": 1, "platform": "ios", "rows": {"i.total": 3000}}
        self.assertEqual(csb.evaluate(baseline(), m)[0], [])

    def test_ratchet_note_when_far_below_the_exception_ceiling(self):
        problems, notes = csb.evaluate(baseline(), measurement(**{"a.over": 1000}))
        self.assertEqual(problems, [])
        self.assertTrue(any("RATCHET" in n and "a.over" in n for n in notes))

    def test_ratchet_note_when_far_below_the_baseline(self):
        _, notes = csb.evaluate(baseline(), measurement(**{"a.frozen": 400}))
        self.assertTrue(any("RATCHET" in n and "a.frozen" in n for n in notes))

    def test_unreadable_measurement_raises(self):
        for bad in (
            [], {"schema": 1, "platform": "android", "rows": {}},
            {"schema": 1, "platform": "android"},
            {"schema": 1, "platform": "plan9", "rows": {"a.total": 1}},
            {"schema": 7, "platform": "android", "rows": {"a.total": 1}},
            {"schema": 1, "platform": "android", "rows": {"a.total": "100"}},
            {"schema": 1, "platform": "android", "rows": {"a.total": True}},
            {"schema": 1, "platform": "android", "rows": {"a.total": -1}},
        ):
            with self.subTest(bad=bad):
                with self.assertRaises(csb.Unreadable):
                    csb.evaluate(baseline(), bad)


class CompareToBaseTest(unittest.TestCase):
    def test_identical_is_clean(self):
        self.assertEqual(csb.compare_to_base(baseline(), baseline()), [])

    def test_ceiling_raised_through_a_changed_input_is_red(self):
        new = baseline()
        new["rows"][2]["t2_bytes"] = 400  # bileşen tavanı 220 → 440
        new["rows"][2]["ceiling_bytes"] = 440
        self.assertIn("CEILING_RAISED", codes(csb.compare_to_base(baseline(), new)))

    def test_existing_exception_may_not_be_raised(self):
        new = baseline()
        new["rows"][1]["t2_bytes"] = 1300
        new["exceptions"][0]["ceiling_bytes"] = 1300
        self.assertIn("CEILING_RAISED", codes(csb.compare_to_base(baseline(), new)))

    def test_lowering_is_allowed(self):
        new = baseline()
        new["exceptions"][0]["ceiling_bytes"] = 1150  # ratchet aşağı
        new["rows"][3]["t2_bytes"] = 450
        new["rows"][3]["ceiling_bytes"] = 450
        self.assertEqual(csb.compare_to_base(baseline(), new), [])

    def test_a_new_valid_exception_is_the_one_allowed_raise(self):
        # Taban: T2 henüz kural tavanının (1100) altında, istisna yok → etkin tavan 1100.
        base = baseline()
        base["exceptions"] = []
        base["rows"][1]["t2_bytes"] = 1000
        # Yeni: T2 1200'e çıktı ve geçerli YENİ istisna kaydı var → etkin tavan 1200.
        new = baseline()
        self.assertEqual(csb.compare_to_base(base, new), [])
        # Aynı T2 artışı istisnasız: etkin tavan 1100'de kalır, artış yok, temiz.
        no_exception = baseline()
        no_exception["exceptions"] = []
        self.assertEqual(csb.compare_to_base(base, no_exception), [])

    def test_a_removed_row_is_red(self):
        new = baseline()
        del new["rows"][3]
        self.assertIn("ROW_REMOVED", codes(csb.compare_to_base(baseline(), new)))

    def test_a_new_row_is_allowed(self):
        new = baseline()
        new["rows"].append(row("a.new", "component", "t2x1.10", None, 10, 11))
        self.assertEqual(csb.compare_to_base(baseline(), new), [])

    def test_loosening_the_kind_is_red(self):
        new = baseline()
        new["rows"][3] = row("a.frozen", "component", "t2x1.10", None, 500, 550)
        self.assertIn("CEILING_RAISED", codes(csb.compare_to_base(baseline(), new)))

    def test_no_base_baseline_is_not_an_error(self):
        self.assertEqual(csb.compare_to_base(None, baseline()), [])

    def test_moving_a_ci_row_to_local_is_red(self):
        # Gözden geçiren deliği: measured_in=local satırlar CI'da hiç okunmuyor.
        for index in (0, 1, 2, 3, 5):  # a.total, a.over, a.comp, a.frozen, i.total
            with self.subTest(row=baseline()["rows"][index]["id"]):
                new = baseline()
                new["rows"][index]["measured_in"] = "local"
                self.assertIn("ROW_CHANGED", codes(csb.compare_to_base(baseline(), new)))

    def test_moving_a_local_row_to_ci_is_allowed(self):
        new = baseline()
        new["rows"][4]["measured_in"] = "ci"  # a.local → ci: sıkılaştırma
        self.assertEqual(csb.compare_to_base(baseline(), new), [])

    def test_changing_platform_kind_or_rule_is_red(self):
        for field, value in (("platform", "ios"), ("kind", "component"), ("rule", "t2x1.10")):
            with self.subTest(field=field):
                new = baseline()
                new["rows"][3][field] = value  # a.frozen
                self.assertIn("ROW_CHANGED", codes(csb.compare_to_base(baseline(), new)))

    def test_raising_t1_is_red_but_lowering_is_allowed(self):
        raised = baseline()
        raised["rows"][0]["t1_bytes"] = 1100
        raised["rows"][0]["ceiling_bytes"] = 1210
        self.assertIn("ROW_CHANGED", codes(csb.compare_to_base(baseline(), raised)))
        lowered = baseline()
        lowered["rows"][0]["t1_bytes"] = 900
        lowered["rows"][0]["ceiling_bytes"] = 990
        self.assertEqual(csb.compare_to_base(baseline(), lowered), [])

    def run_main(self, tmp, baseline_obj, measurement_text=None, base_text=None, measurement_arg=None,
                 base_arg=None):
        base_path = Path(tmp) / "b.json"
        base_path.write_text(json.dumps(baseline_obj))
        args = [sys.executable, "-B", str(SCRIPT), "--baseline", str(base_path)]
        if measurement_text is not None:
            (Path(tmp) / "m.json").write_text(measurement_text)
            args += ["--measurement", str(Path(tmp) / "m.json")]
        if measurement_arg is not None:
            args += ["--measurement", measurement_arg]
        if base_text is not None:
            (Path(tmp) / "old.json").write_text(base_text)
            args += ["--base-baseline", str(Path(tmp) / "old.json")]
        if base_arg is not None:
            args += ["--base-baseline", base_arg]
        return subprocess.run(args, capture_output=True, text=True, timeout=60)

    def test_null_or_empty_measurement_argument_is_unreadable_not_green(self):
        with tempfile.TemporaryDirectory() as tmp:
            for text in ("null", "[]", "{}", "0", "false"):
                with self.subTest(measurement=text):
                    result = self.run_main(tmp, baseline(), measurement_text=text)
                    self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
            result = self.run_main(tmp, baseline(), measurement_arg="")
            self.assertEqual(result.returncode, 2, result.stdout + result.stderr)

    def test_null_empty_or_rowless_base_baseline_is_unreadable_not_green(self):
        with tempfile.TemporaryDirectory() as tmp:
            for text in ("null", "[]", "{}", '{"schema": 1, "rows": []}', "0"):
                with self.subTest(base=text):
                    result = self.run_main(tmp, baseline(), base_text=text)
                    self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
            result = self.run_main(tmp, baseline(), base_arg="")
            self.assertEqual(result.returncode, 2, result.stdout + result.stderr)

    def test_malformed_baseline_entries_are_red_not_a_traceback(self):
        for mutate in (
            lambda b: b["exceptions"][0].__setitem__("row", ["a.over"]),
            lambda b: b["rows"][0].__setitem__("id", ["a.total"]),
            lambda b: b["rows"][0].__setitem__("id", {"x": 1}),
        ):
            bad = baseline()
            mutate(bad)
            with tempfile.TemporaryDirectory() as tmp:
                result = self.run_main(tmp, bad)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertNotIn("Traceback", result.stderr)
        with tempfile.TemporaryDirectory() as tmp:
            result = self.run_main(tmp, [])
        self.assertIn(result.returncode, (1, 2), result.stdout + result.stderr)
        self.assertNotIn("Traceback", result.stderr)

    def test_exception_ticket_must_look_like_a_ticket(self):
        for ticket in ("-", "x", "OST-", "ost-1", "OST-1 "):
            with self.subTest(ticket=ticket):
                bad = baseline()
                bad["exceptions"][0]["ticket"] = ticket
                self.assertIn("EXC_FIELD", codes(csb.validate_baseline(bad)))
        good = baseline()
        good["exceptions"][0]["ticket"] = "OST-127"
        self.assertEqual(csb.validate_baseline(good), [])

    def test_changed_fields_are_reported_through_the_command_line(self):
        new = baseline()
        new["rows"][0]["measured_in"] = "local"
        with tempfile.TemporaryDirectory() as tmp:
            old_path, new_path = Path(tmp) / "old.json", Path(tmp) / "new.json"
            old_path.write_text(json.dumps(baseline()))
            new_path.write_text(json.dumps(new))
            result = subprocess.run(
                [sys.executable, "-B", str(SCRIPT), "--baseline", str(new_path),
                 "--base-baseline", str(old_path)], capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("ROW_CHANGED", result.stdout)


class CommandLineTest(unittest.TestCase):
    def run_cli(self, *args):
        return subprocess.run(
            [sys.executable, "-B", str(SCRIPT), *args],
            capture_output=True, text=True, timeout=120,
        )

    def write(self, directory, name, data):
        path = Path(directory) / name
        path.write_text(data if isinstance(data, str) else json.dumps(data))
        return str(path)

    def test_green_run_exits_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            b = self.write(tmp, "b.json", baseline())
            m = self.write(tmp, "m.json", measurement())
            result = self.run_cli("--baseline", b, "--measurement", m)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_violation_exits_one_and_names_the_row(self):
        with tempfile.TemporaryDirectory() as tmp:
            b = self.write(tmp, "b.json", baseline())
            m = self.write(tmp, "m.json", measurement(**{"a.total": 5000}))
            result = self.run_cli("--baseline", b, "--measurement", m)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("a.total", result.stdout + result.stderr)

    def test_missing_bad_or_empty_measurement_exits_two(self):
        with tempfile.TemporaryDirectory() as tmp:
            b = self.write(tmp, "b.json", baseline())
            missing = str(Path(tmp) / "yok.json")
            self.assertEqual(self.run_cli("--baseline", b, "--measurement", missing).returncode, 2)
            broken = self.write(tmp, "broken.json", "{not json")
            self.assertEqual(self.run_cli("--baseline", b, "--measurement", broken).returncode, 2)
            empty = self.write(tmp, "empty.json", {"schema": 1, "platform": "android", "rows": {}})
            self.assertEqual(self.run_cli("--baseline", b, "--measurement", empty).returncode, 2)

    def test_bad_baseline_exits_one(self):
        with tempfile.TemporaryDirectory() as tmp:
            data = baseline()
            data["rows"][0]["ceiling_bytes"] = 1
            b = self.write(tmp, "b.json", data)
            m = self.write(tmp, "m.json", measurement())
            self.assertEqual(self.run_cli("--baseline", b, "--measurement", m).returncode, 1)

    def test_baseline_only_mode_validates_the_real_file(self):
        result = self.run_cli("--baseline", str(REAL_BASELINE))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_unraised_ceiling_gate_against_a_base_baseline(self):
        with tempfile.TemporaryDirectory() as tmp:
            old = baseline()
            new = copy.deepcopy(old)
            new["rows"][2]["t2_bytes"] = 400
            new["rows"][2]["ceiling_bytes"] = 440
            o = self.write(tmp, "old.json", old)
            n = self.write(tmp, "new.json", new)
            self.assertEqual(self.run_cli("--baseline", n, "--base-baseline", o).returncode, 1)
            self.assertEqual(self.run_cli("--baseline", o, "--base-baseline", o).returncode, 0)

    def test_output_never_carries_local_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            b = self.write(tmp, "b.json", baseline())
            m = self.write(tmp, "m.json", measurement(**{"a.total": 5000}))
            result = self.run_cli("--baseline", b, "--measurement", m)
            text = result.stdout + result.stderr
            self.assertNotIn(tmp, text)
            # Kalıp burada YAZILMAZ: depodaki yerel yol kapısının kendi kalıbı kullanılır.
            self.assertIsNone(check_licenses.LOCAL_PATH_RE.search(text), text)


if __name__ == "__main__":
    unittest.main()
