"""check_coverage: taban altı kırmızı, ölçülemeyen yeşil sayılmaz, taban dosyası sağlam."""

import contextlib
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

import check_coverage as cc

LCOV_80 = (
    "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\n"
    "SF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n"
)  # %80,0


class CheckCoverageTest(unittest.TestCase):
    def targets(self, floor):
        return {"t": {"floor": floor, "prefix": "lib/"}}

    def test_exactly_at_floor_passes(self):
        self.assertEqual(cc.check("t", LCOV_80, self.targets(80.0))[0], 0)

    def test_deliberate_regression_is_red(self):
        # Kasıtlı gerileme: aynı ölçüm, taban 80,1'e çekilince (= kapsama bir satır düştü) kırmızı.
        code, msg = cc.check("t", LCOV_80, self.targets(80.1))
        self.assertEqual(code, 1)
        self.assertIn('gerileme', msg)

    def test_one_line_lost_in_real_shaped_lcov_is_red(self):
        # 1000 satırın 923'ü = %92,3 tam taban; bir satır kaybı kırmızı olmalı.
        at = "SF:lib/x.dart\nLF:1000\nLH:923\nend_of_record\n"
        lost = "SF:lib/x.dart\nLF:1000\nLH:922\nend_of_record\n"
        t = {"app": {"floor": 92.3, "prefix": "lib/"}}
        self.assertEqual(cc.check("app", at, t)[0], 0)
        self.assertEqual(cc.check("app", lost, t)[0], 1)

    def test_unmeasurable_is_not_green(self):
        for text in ("", "SF:test/x.dart\nLF:5\nLH:5\nend_of_record\n",
                     "SF:lib/a.dart\nLF:0\nLH:0\nend_of_record\n"):
            self.assertEqual(cc.check("t", text, self.targets(1.0))[0], 2)

    def test_unknown_target_is_error(self):
        self.assertEqual(cc.check("yok", LCOV_80, self.targets(1.0))[0], 2)

    def test_repo_floor_file_has_the_three_h8_floors(self):
        t = cc.load_targets()
        self.assertEqual(sorted(t), ['app', 'ostinato_audio', 'ostinato_posture'])
        # Kaynak: Denetim Kod §3, iki ondalık (Yönetim kararı 2026-12-02): audio 1683/1787 = %94,18
        # (Kılavuz '%94,2' yuvarlama), app 22585/24464 = %92,32. Daha altına inmek yeni karar ister.
        self.assertGreaterEqual(t['app']['floor'], 91.81)
        self.assertGreaterEqual(t['ostinato_audio']['floor'], 94.18)
        self.assertGreaterEqual(t['ostinato_posture']['floor'], 74.48)

    def test_audio_floor_is_the_measured_1683_of_1787_and_one_line_less_is_red(self):
        t = cc.load_targets()
        at = "SF:lib/x.dart\nLF:1787\nLH:1683\nend_of_record\n"
        lost = "SF:lib/x.dart\nLF:1787\nLH:1682\nend_of_record\n"
        self.assertEqual(cc.check("ostinato_audio", at, t)[0], 0)
        self.assertEqual(cc.check("ostinato_audio", lost, t)[0], 1)

    def test_app_floor_is_the_ci_measured_17287_of_18828_floored_and_lower_is_red(self):
        # Kaynak: #146 CI ölçümü (job 143430956804, Linux) 17287/18828 = %91,8154; yerel (macOS)
        # 17288/18828 = %91,8207 (3 koşu aynı + koşu 37). CI SAYISI KAZANIR (taban dosyası $note kuralı):
        # taban = CI ölçümünün iki ondalığa AŞAĞI kesimi 91,81. 18828 satırda 91,81'i tutan en az isabet
        # 17286 (%91,8101); bir satır az (17285 = %91,8049) KIRMIZI.
        t = cc.load_targets()
        local = "SF:lib/x.dart\nLF:18828\nLH:17288\nend_of_record\n"  # yerel ölçüm
        ci = "SF:lib/x.dart\nLF:18828\nLH:17287\nend_of_record\n"  # CI ölçümü
        edge = "SF:lib/x.dart\nLF:18828\nLH:17286\nend_of_record\n"  # taban üstü son satır
        low = "SF:lib/x.dart\nLF:18828\nLH:17285\nend_of_record\n"  # tabandan 1 satır az
        self.assertEqual(cc.check("app", local, t)[0], 0)
        self.assertEqual(cc.check("app", ci, t)[0], 0)
        self.assertEqual(cc.check("app", edge, t)[0], 0)
        self.assertEqual(cc.check("app", low, t)[0], 1)

    def test_posture_floor_is_the_measured_98_of_98_and_97_is_red(self):
        # OST-128: duruş paketi 73/98 (%74,49; taban 74,48) → pose_source/surface_state davranış testleriyle
        # 98/98 (%100,00); taban ölçümün aşağı kesimi 100,0 (yükseltme). Taban − 1 satır KIRMIZI korunur
        # (eski 73/98 ölçümü artık taban altı ve asgari %80 altıdır: geri dönüş kırmızı).
        t = cc.load_targets()
        at = "SF:lib/x.dart\nLF:98\nLH:98\nend_of_record\n"
        lost = "SF:lib/x.dart\nLF:98\nLH:97\nend_of_record\n"
        old = "SF:lib/x.dart\nLF:98\nLH:73\nend_of_record\n"
        self.assertEqual(cc.check("ostinato_posture", at, t)[0], 0)
        self.assertEqual(cc.check("ostinato_posture", lost, t)[0], 1)
        code, msg = cc.check("ostinato_posture", old, t)
        self.assertEqual(code, 1)
        self.assertIn("asgari", msg)  # asgari %80 önce söyler: eski ölçüm artık 'paket asgarisi altı'

    def test_every_package_would_be_red_just_below_80_percent(self):
        # Asgari kapı gerçek taban dosyasında: %79,9 hiçbir paketi geçirmez, hiçbir paketin tabanı <80 değil.
        t = cc.load_targets()
        below = "SF:lib/x.dart\nLF:1000\nLH:799\nend_of_record\n"
        for name in ("app", "ostinato_audio", "ostinato_posture"):
            self.assertEqual(cc.check(name, below, t)[0], 1, name)

    # ── OST-147 (b): ortak dosyalarda kapsanmayan satır (LF−LH) artmaz ────────
    BASE = (
        "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\n"   # kapsanmayan 1
        "SF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n"   # kapsanmayan 3
        "SF:lib/gone.dart\nLF:50\nLH:50\nend_of_record\n"
    )

    def test_common_loss_zero_when_only_a_file_is_deleted(self):
        # Silme PR'ı: gone.dart silindi (oran düşer, ortak dosyada kayıp YOK) → geçer.
        new = (
            "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\n"
            "SF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n"
        )
        code, msg, bad = cc.common_loss(self.BASE, new, "lib/")
        self.assertEqual(code, 0, msg)
        self.assertEqual(bad, [])

    def test_losing_coverage_of_one_line_in_a_common_file_is_red_and_names_the_file(self):
        # Sabotaj: b.dart'ta bir satırın kapsaması kayboldu (LF aynı, LH −1) → KIRMIZI.
        new = (
            "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\n"
            "SF:lib/b.dart\nLF:10\nLH:6\nend_of_record\n"
        )
        code, msg, bad = cc.common_loss(self.BASE, new, "lib/")
        self.assertEqual(code, 1)
        self.assertEqual(bad, [("lib/b.dart", 3, 4)])
        self.assertIn("lib/b.dart", msg)

    def test_deleting_a_covered_line_in_a_common_file_is_green(self):
        # Aynı dosyada KAPSANMIŞ satır silindi (LF −1, LH −1): kapsanmayan sayı aynı → YEŞİL
        # (#143 practice_loop_screen LH 611→603, LF 661→653; LH denetimi yanlış kırmızı verirdi).
        new = (
            "SF:lib/a.dart\nLF:9\nLH:8\nend_of_record\n"
            "SF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n"
        )
        code, msg, bad = cc.common_loss(self.BASE, new, "lib/")
        self.assertEqual(code, 0, msg)
        self.assertEqual(bad, [])

    def test_deleting_an_uncovered_line_is_green_and_adding_an_uncovered_line_is_red(self):
        fewer = ("SF:lib/a.dart\nLF:9\nLH:9\nend_of_record\n"   # kapsanmayan 1→0
                 "SF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n")
        more = ("SF:lib/a.dart\nLF:11\nLH:9\nend_of_record\n"    # kapsanmayan 1→2
                "SF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n")
        self.assertEqual(cc.common_loss(self.BASE, fewer, "lib/")[0], 0)
        self.assertEqual(cc.common_loss(self.BASE, more, "lib/")[0], 1)

    def test_common_loss_is_per_file_a_gain_elsewhere_does_not_mask_it(self):
        new = (
            "SF:lib/a.dart\nLF:10\nLH:10\nend_of_record\n"  # kapsanmayan 1→0
            "SF:lib/b.dart\nLF:10\nLH:6\nend_of_record\n"   # kapsanmayan 3→4
        )
        self.assertEqual(cc.common_loss(self.BASE, new, "lib/")[0], 1)

    def test_common_loss_gain_and_new_file_pass(self):
        new = (
            "SF:lib/a.dart\nLF:10\nLH:10\nend_of_record\n"
            "SF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n"
            "SF:lib/fresh.dart\nLF:5\nLH:0\nend_of_record\n"
        )
        self.assertEqual(cc.common_loss(self.BASE, new, "lib/")[0], 0)

    def test_common_loss_ignores_other_prefixes(self):
        base = "SF:test/x.dart\nLF:5\nLH:5\nend_of_record\nSF:lib/a.dart\nLF:5\nLH:5\nend_of_record\n"
        new = "SF:test/x.dart\nLF:5\nLH:1\nend_of_record\nSF:lib/a.dart\nLF:5\nLH:5\nend_of_record\n"
        self.assertEqual(cc.common_loss(base, new, "lib/")[0], 0)

    def test_common_loss_fail_closed_when_base_or_common_set_is_empty(self):
        new = "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\n"
        self.assertEqual(cc.common_loss("", new, "lib/")[0], 2)
        # ortak dosya yok (tüm dosyalar yeniden adlandırılmış): kıyaslanamaz → yeşil SAYILMAZ
        disjoint = "SF:lib/zzz.dart\nLF:10\nLH:9\nend_of_record\n"
        self.assertEqual(cc.common_loss(new, disjoint, "lib/")[0], 2)

    def test_cli_base_flag_fails_on_lost_coverage_even_if_ratio_is_above_floor(self):
        with tempfile.TemporaryDirectory() as d:
            base = Path(d) / "base.info"
            new = Path(d) / "new.info"
            base.write_text("SF:lib/a.dart\nLF:100\nLH:60\nend_of_record\n"
                            "SF:lib/b.dart\nLF:100\nLH:60\nend_of_record\n", encoding="utf-8")
            # a.dart bir satırın kapsamasını kaybetti (LF aynı, LH −1), ama b.dart +30 → oran taban
            # üstünde; kapı yine KIRMIZI.
            new.write_text("SF:lib/a.dart\nLF:100\nLH:59\nend_of_record\n"
                           "SF:lib/b.dart\nLF:100\nLH:90\nend_of_record\n", encoding="utf-8")
            floor = Path(d) / "floor.json"
            floor.write_text(json.dumps({"targets": {"t": {"floor": 50.0, "prefix": "lib/"}}}),
                             encoding="utf-8")
            old = cc.FLOOR_FILE
            cc.FLOOR_FILE = floor
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(
                        cc.main(["check_coverage.py", "t", str(new), "--base", str(base)]), 1)
                    # --base olmadan aynı girdi yeşil (taban kuralı değişmedi)
                    self.assertEqual(cc.main(["check_coverage.py", "t", str(new)]), 0)
            finally:
                cc.FLOOR_FILE = old

    def test_cli_missing_lcov_is_2(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = cc.main(['check_coverage.py', 'app', '/nonexistent/lcov.info'])
        self.assertEqual(code, 2)

    def test_cli_reads_a_file_and_returns_gate_code(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / 'lcov.info'
            p.write_text("SF:lib/x.dart\nLF:100\nLH:10\nend_of_record\n", encoding='utf-8')
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(cc.main(['check_coverage.py', 'app', str(p)]), 1)

    def test_builtin_selftest_passes(self):
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(cc.selftest(), 0)

    # ── OST-128: paket asgarisi (%80) + değişen satır kapsaması; taban kuralları YUKARIDA aynen ──
    def test_package_minimum_is_red_even_when_floor_is_lower(self):
        # Taban 70, asgari 80: %75 taban üstü ama asgari altı → KIRMIZI ve mesaj asgariyi söyler.
        t = {"p": {"floor": 70.0, "minimum": 80.0, "prefix": "lib/"}}
        at75 = "SF:lib/a.dart\nLF:100\nLH:75\nend_of_record\n"
        at80 = "SF:lib/a.dart\nLF:100\nLH:80\nend_of_record\n"
        code, msg = cc.check("p", at75, t)
        self.assertEqual(code, 1)
        self.assertIn("asgari", msg)
        self.assertEqual(cc.check("p", at80, t)[0], 0)
        lost = "SF:lib/a.dart\nLF:100\nLH:79\nend_of_record\n"  # tam asgarinin 1 satır altı
        self.assertEqual(cc.check("p", lost, t)[0], 1)

    def test_target_without_minimum_keeps_old_behaviour(self):
        self.assertEqual(cc.check("t", LCOV_80, self.targets(80.0))[0], 0)

    def test_repo_floor_file_has_package_minimum_80_and_posture_is_at_least_80(self):
        t = cc.load_targets()
        for name in ("app", "ostinato_audio", "ostinato_posture"):
            self.assertGreaterEqual(t[name]["minimum"], 80.0, name)
            self.assertGreaterEqual(t[name]["floor"], t[name]["minimum"], name)
        self.assertEqual(t["app"]["root"], ".")
        self.assertEqual(t["ostinato_audio"]["root"], "packages/ostinato_audio")
        self.assertEqual(t["ostinato_posture"]["root"], "packages/ostinato_posture")

    DIFF = (
        "diff --git a/lib/a.dart b/lib/a.dart\n--- a/lib/a.dart\n+++ b/lib/a.dart\n"
        "@@ -3,0 +4,3 @@ x\n+  one();\n+  two();\n+  three();\n"
        "@@ -20 +22 @@ y\n+  four();\n"
    )  # a.dart: eklenen satırlar 4,5,6,22
    LCOV_A = ("SF:lib/a.dart\nDA:4,1\nDA:5,1\nDA:6,0\nDA:22,3\nDA:9,0\nLF:5\nLH:3\nend_of_record\n")

    def test_parse_diff_collects_added_lines_per_file(self):
        self.assertEqual(cc.parse_diff_added(self.DIFF), {"lib/a.dart": [4, 5, 6, 22]})

    def test_parse_diff_ignores_deletions_and_dev_null(self):
        gone = ("diff --git a/lib/g.dart b/lib/g.dart\n--- a/lib/g.dart\n+++ /dev/null\n"
                "@@ -1,5 +0,0 @@\n-a\n-b\n")
        self.assertEqual(cc.parse_diff_added(gone), {})

    def test_diff_coverage_exactly_80_passes_and_below_is_red(self):
        # Eklenen yürütülebilir satırlar 4,5,6,22 → 3/4 = %75 (9. satır diff'te değil, sayılmaz).
        code, msg = cc.diff_coverage(self.LCOV_A, self.DIFF, "lib/", ".", 80.0)
        self.assertEqual(code, 1)
        self.assertIn("lib/a.dart", msg)
        ok = self.LCOV_A.replace("DA:6,0", "DA:6,2")  # 4/4
        self.assertEqual(cc.diff_coverage(ok, self.DIFF, "lib/", ".", 80.0)[0], 0)
        five = ("diff --git a/lib/a.dart b/lib/a.dart\n--- a/lib/a.dart\n+++ b/lib/a.dart\n"
                "@@ -0,0 +1,5 @@\n+1\n+2\n+3\n+4\n+5\n")
        lc5 = "SF:lib/a.dart\n" + "".join(f"DA:{i},{1 if i < 5 else 0}\n" for i in range(1, 6)) + "end_of_record\n"
        self.assertEqual(cc.diff_coverage(lc5, five, "lib/", ".", 80.0)[0], 0)  # 4/5 = %80 tam
        lc5b = lc5.replace("DA:4,1", "DA:4,0")  # 3/5 = %60
        self.assertEqual(cc.diff_coverage(lc5b, five, "lib/", ".", 80.0)[0], 1)

    def test_diff_coverage_non_executable_added_lines_do_not_count(self):
        # 4 satır eklendi; lcov yalnız 2'sini yürütülebilir sayıyor (ikisi kapsanmış) → geçer.
        d = ("diff --git a/lib/a.dart b/lib/a.dart\n--- a/lib/a.dart\n+++ b/lib/a.dart\n"
             "@@ -0,0 +1,4 @@\n+// not\n+x();\n+}\n+y();\n")
        lc = "SF:lib/a.dart\nDA:2,1\nDA:4,1\nend_of_record\n"
        self.assertEqual(cc.diff_coverage(lc, d, "lib/", ".", 80.0)[0], 0)

    def test_diff_coverage_no_executable_changed_lines_is_green_with_note(self):
        d = ("diff --git a/lib/a.dart b/lib/a.dart\n--- a/lib/a.dart\n+++ b/lib/a.dart\n"
             "@@ -0,0 +1 @@\n+// yorum\n")
        code, msg = cc.diff_coverage("SF:lib/a.dart\nDA:1,0\nend_of_record\n".replace("DA:1,0\n", ""), d,
                                     "lib/", ".", 80.0)
        self.assertEqual(code, 0)
        self.assertIn("yürütülebilir", msg)

    def test_diff_coverage_new_file_missing_from_lcov_is_red(self):
        # Hiçbir test yüklemediği için lcov'da kaydı olmayan yeni dosya: boş/yorum satırları hariç
        # eklenen kod KAPSANMAMIŞ sayılır (sessiz yeşil yok).
        d = ("diff --git a/lib/new.dart b/lib/new.dart\n--- /dev/null\n+++ b/lib/new.dart\n"
             "@@ -0,0 +1,4 @@\n+// başlık\n+\n+void f() {}\n+void g() {}\n")
        code, msg = cc.diff_coverage("SF:lib/other.dart\nDA:1,1\nend_of_record\n", d, "lib/", ".", 80.0)
        self.assertEqual(code, 1)
        self.assertIn("lib/new.dart", msg)

    # OST-225 (H-29): üretilmiş ileti kimliği haritası. YALNIZ bu yol, YALNIZ lcov'da kaydı yokken, YALNIZ iki
    # harita girdisi kalıbına uyan eklenen satırlar kod sayılmaz; kapı sayıyı açıkça yazar.
    MAP_PATH = "lib/app/app_message_ids.dart"
    ID_ENTRY = '  ("Ready", "Hazır"): "00077e394f74e8ae",'
    PH_ENTRY = '  "0044bc1077ff95c1": {"v0": 1, "v1": 1},'

    @staticmethod
    def added(path, lines, start=10):
        body = "".join(f"+{ln}\n" for ln in lines)
        return (f"diff --git a/{path} b/{path}\n--- a/{path}\n+++ b/{path}\n"
                f"@@ -0,0 +{start},{len(lines)} @@\n{body}")

    def test_msgid_map_entries_without_lcov_record_are_not_code_and_the_gate_says_so(self):
        d = self.added(self.MAP_PATH, [self.ID_ENTRY, self.ID_ENTRY, self.PH_ENTRY, self.PH_ENTRY])
        lc = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0)
        self.assertEqual(code, 0)
        self.assertIn("app_message_ids.dart: 4 harita satırı kod sayılmadı", msg)

    def test_msgid_map_note_is_also_printed_when_the_gate_is_red_for_another_file(self):
        d = (self.added(self.MAP_PATH, [self.ID_ENTRY, self.PH_ENTRY])
             + self.added("lib/b.dart", ["x();"], start=1))
        lc = "SF:lib/b.dart\nDA:1,0\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0)
        self.assertEqual(code, 1)
        self.assertIn("lib/b.dart", msg)
        self.assertIn("app_message_ids.dart: 2 harita satırı kod sayılmadı", msg)

    def test_msgid_map_a_non_entry_added_line_in_the_same_file_is_still_uncovered(self):
        d = self.added(self.MAP_PATH, [self.ID_ENTRY, self.PH_ENTRY, "void f() {}"])
        lc = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0)
        self.assertEqual(code, 1)
        self.assertIn("0/1", msg)
        self.assertIn("app_message_ids.dart: 2 harita satırı kod sayılmadı", msg)

    def test_msgid_map_pattern_in_any_other_file_without_lcov_is_still_uncovered(self):
        lc = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"
        for other in ("lib/app/other_ids.dart", "lib/app/app_message_ids_copy.dart",
                      "packages/p/lib/app/app_message_ids.dart",
                      "lib/App/app_message_ids.dart", "lib/app/App_Message_Ids.dart"):  # yol tam eşitlik, büyük/küçük harf dahil
            root = "packages/p" if other.startswith("packages/") else "."
            d = self.added(other, [self.ID_ENTRY, self.PH_ENTRY])
            code, msg = cc.diff_coverage(lc, d, "lib/", root, 80.0)
            self.assertEqual(code, 1, other)
            self.assertNotIn("harita satırı kod sayılmadı", msg, other)

    def test_msgid_map_rule_is_off_once_the_file_has_an_lcov_record(self):
        # Dosya lcov'a girdi: eski kural geçerli (yalnız DA'lı satırlar), harita istisnası devrede değil.
        d = self.added(self.MAP_PATH, ["void f() {}", self.ID_ENTRY, self.PH_ENTRY], start=1)
        lc = f"SF:{self.MAP_PATH}\nDA:1,0\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0)
        self.assertEqual(code, 1)
        self.assertIn("0/1", msg)
        self.assertNotIn("harita satırı kod sayılmadı", msg)

    # Sabit aç/kapa satırı: yalnız lcov kaydı olmayan dosyada `const bool ad = true|false;` kod sayılmaz.
    SWITCH_PATH = "lib/app/switches.dart"
    SWITCHES = ["const bool aOpen = true;", "const bool bOpen = false;"]
    OTHER_LCOV = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"

    def test_switch_lines_without_lcov_record_are_not_code_and_the_gate_lists_file_and_count(self):
        d = self.added(self.SWITCH_PATH, self.SWITCHES)
        code, msg = cc.diff_coverage(self.OTHER_LCOV, d, "lib/", ".", 80.0)
        self.assertEqual(code, 0, msg)
        self.assertIn(f"sabit aç/kapa satırı {self.SWITCH_PATH}: 2 satır kod sayılmadı", msg)

    def test_switch_line_in_a_recorded_file_still_counts(self):
        d = self.added(self.SWITCH_PATH, self.SWITCHES[:1], start=1)
        lc = f"SF:{self.SWITCH_PATH}\nDA:1,0\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0)
        self.assertEqual(code, 1, msg)
        self.assertIn("0/1", msg)
        self.assertNotIn("sabit aç/kapa satırı", msg)

    def test_other_constants_and_forms_still_count(self):
        for line in ("const int a = 1;", "const String a = 'true';", "const a = true;",
                     "const bool a = b;", "const bool a = !kReleaseMode;", "const bool a = true || b;",
                     "const bool a = true; f();", "const bool a = true; // x", "  const bool a = true;",
                     "static const bool a = true;", "final bool a = true;", "const bool a =", "const bool a = true;\r"):
            d = (f"--- a/{self.SWITCH_PATH}\n+++ b/{self.SWITCH_PATH}\n@@ -0,0 +1,1 @@\n+{line}")
            self.assertIsNone(cc._CONST_SWITCH.fullmatch(line), repr(line))
            if "\r" not in line:
                code, msg = cc.diff_coverage(self.OTHER_LCOV, d, "lib/", ".", 80.0)
                self.assertEqual(code, 1, line)

    def test_other_code_in_the_same_unrecorded_file_still_counts(self):
        d = self.added(self.SWITCH_PATH, self.SWITCHES + ["void f() {}"])
        code, msg = cc.diff_coverage(self.OTHER_LCOV, d, "lib/", ".", 80.0)
        self.assertEqual(code, 1, msg)
        self.assertIn("0/1", msg)
        self.assertIn(": 2 satır kod sayılmadı", msg)

    def test_switch_line_followed_by_code_after_a_bare_carriage_return_still_counts(self):
        # Gerçek git + gerçek kapı yolu: yalın `\r`'den sonraki kod satırla birlikte sayılır.
        with tempfile.TemporaryDirectory() as d:
            def git(*a):
                subprocess.run(["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@example.invalid",
                                "-c", "core.autocrlf=false", *a], check=True, capture_output=True)
            git("init", "-q")
            git("commit", "-q", "--allow-empty", "-m", "base")
            git("branch", "base")
            target = Path(d) / self.SWITCH_PATH
            target.parent.mkdir(parents=True)
            target.write_bytes(b"const bool aOpen = true;\rvoid f() {}\n")
            git("add", "-A")
            git("commit", "-q", "-m", "switch")
            cwd = os.getcwd()
            os.chdir(d)
            try:
                diff = cc.git_diff("base", "lib")
            finally:
                os.chdir(cwd)
        code, msg = cc.diff_coverage(self.OTHER_LCOV, diff, "lib/", ".", 80.0)
        self.assertEqual(code, 1, msg)
        self.assertIn("0/1", msg)
        self.assertNotIn("sabit aç/kapa satırı", msg)

    def test_msgid_map_entry_pattern_is_narrow(self):
        lc = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"
        for body in ('  ("Ready", "Hazır"): foo(),', '  "xyz": {"v0": 1},', '  "00077e394f74e8ae": run(),',
                     '  ("a", "b"): "c", doIt();', 'final x = {"v0": 1};',
                     '  ("a", "b"): "00077e394f74e8ae"; evil(); "00077e394f74e8ae",',
                     '  "00077e394f74e8ae": {"v0": 1}; evil(); {"v1": 2},',
                     '  ("a", "b"): "0007",',
                     '  ("Ready", "Hazır"): "00077e394f74e8ae", // yorum',
                     '  ("Ready", "Hazır"): "00077e394f74e8ae", ',
                     '  ("Ready", "Hazır"): "00077E394F74E8AE",',
                     '  ("${evil()}", "b"): "00077e394f74e8ae",',
                     '  "00077e394f74e8ae": {"k": "${evil()}"},'):
            d = self.added(self.MAP_PATH, [body])
            code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0)
            self.assertEqual(code, 1, body)
            self.assertNotIn("harita satırı kod sayılmadı", msg, body)

    def test_msgid_map_plural_source_entries_use_the_placeholder_shaped_pattern(self):
        d = self.added(self.MAP_PATH, ['  "1e1a87f93ef87382": {"enOne": "{v0}h ago", "trOne": "{v0} saat önce"},'])
        code, msg = cc.diff_coverage("SF:lib/other.dart\nDA:1,1\nend_of_record\n", d, "lib/", ".", 80.0)
        self.assertEqual(code, 0)
        self.assertIn("app_message_ids.dart: 1 harita satırı kod sayılmadı", msg)

    # OST-231 (H-29 ek): yalnız sabit metin taşıyan elle yazılmış dosya (örn. *_copy.dart). YOL LİSTESİ YOK;
    # DOSYANIN TAMAMINA bakan izin listesi: lcov kaydı yok VE her satır tanınan sabit kalıp → eklenen satırlar
    # kod sayılmaz. Tanınmayan TEK satır kuralı o dosya için kapatır (kuşkuda kırmızı).
    COPY_PATH = "lib/app/screens/settings_copy.dart"
    COPY = (
        "import '../ui_copy.dart';\n"
        "\n"
        "/// Settings copy. Mirrored in `content/ui/settings.json`.\n"
        "abstract final class SettingsCopy {\n"
        "  /// Mic body.\n"
        "  static const UiCopy micBody = (\n"
        "    'In measured practice the microphone listens. It\\'s fine.',\n"
        "    'Ölçülü pratikte mikrofon dinler.',\n"
        "  );\n"
        "\n"
        "  static const UiCopy pending = ('Awaiting review.', 'İnceleme bekliyor.');\n"
        "  static const String label = \"Settings\";\n"
        "  static const int max = 3;\n"
        "  static const List<UiCopy> all = [micBody, pending];\n"
        "  static const List<UiCopy> more = [\n"
        "    ...all, // yayma\n"
        "    micBody,\n"
        "  ];\n"
        "}\n"
    )

    @staticmethod
    def whole_file_diff(path, text):
        return CheckCoverageTest.added(path, text.rstrip("\n").split("\n"), start=1)

    @staticmethod
    def src(**files):
        return {k.replace("__", "/"): v for k, v in files.items()}.get

    def run_copy(self, text, lcov="SF:lib/other.dart\nDA:1,1\nend_of_record\n", path=None, diff=None):
        path = path or self.COPY_PATH
        diff = diff or self.whole_file_diff(path, text)
        return cc.diff_coverage(lcov, diff, "lib/", ".", 80.0, source={path: text}.get)

    def test_const_copy_file_without_lcov_record_is_not_code_and_the_gate_lists_file_and_count(self):
        code, msg = self.run_copy(self.COPY)
        self.assertEqual(code, 0, msg)
        self.assertIn(f"sabit metin dosyası {self.COPY_PATH}: ", msg)
        self.assertIn("satır kod sayılmadı", msg)

    def test_const_copy_note_counts_the_lines_that_would_have_been_counted(self):
        code, msg = self.run_copy(self.COPY)
        # 26 satırlık dosyada yorum/boş/kapanış/import dışındaki satırlar sayılırdı; sayı açık yazılır.
        n = sum(1 for ln in self.COPY.split("\n") if ln and not cc._NON_CODE.match(ln))
        self.assertIn(f"{self.COPY_PATH}: {n} satır kod sayılmadı", msg)

    ESCAPES = {
        "final": "  static final UiCopy x = ('a', 'b');",
        "late": "  late String x;",
        "getter": "  String get g => 'a';",
        "arrow": "  static const f = () => 'a';",
        "method": "  String g() {\n    return 'a';\n  }",
        "function body": "  void f() {\n  }",
        "constructor": "  const SettingsCopy();",
        "const constructor call": "  static const UiCopy x = UiCopy('a', 'b');",
        "call parenthesis": "  static const x = foo(1);",
        "call with space": "  static const x = foo (1);",
        "dollar interpolation": "  static const String s = 'a $b';",
        "dollar brace": "  static const String s = '${b}';",
        "escaped dollar": "  static const String s = 'cost \\$5';",
        "string concat": "  static const String s = 'a' + 'b';",
        "ternary": "  static const String s = c ? 'a' : 'b';",
        "cascade": "  static const x = a..b;",
        "generic literal": "  static const l = <String>['a'];",
        "raw string": "  static const String s = r'a';",
        "triple quote": "  static const String s = '''a'''",
        "block comment": "  /* x */",
        "typedef": "  typedef Y = (String, String);",
        "annotation": "  @override",
        "statement": "  doIt();",
        "assignment": "  x = 1;",
        "expression statement": "  foo,",
        "semicolon inside list": "  static const List<String> l = ['a'; evil()];",
        "unterminated": "  static const String s = 'a'",
        "not static const": "  const String s = 'a';  evil();",
    }

    def with_line(self, line):
        return self.COPY.replace("  static const int max = 3;\n", "  static const int max = 3;\n" + line + "\n")

    def test_every_escape_form_closes_the_rule_for_the_whole_file(self):
        for name, line in self.ESCAPES.items():
            text = self.with_line(line)
            self.assertFalse(cc.const_text_file(text), name)
            code, msg = self.run_copy(text)
            self.assertEqual(code, 1, name)
            self.assertNotIn("sabit metin dosyası", msg, name)

    @classmethod
    def in_list(cls, *inner):
        return ("abstract final class C {\n  static const UiCopy a = ('x', 'y');\n"
                "  static const List<UiCopy> l = [\n" + "\n".join(inner) + "\n  ];\n}\n")

    # Gözden geçiren (tur 1): çağrı/dizin/koleksiyon-if/kapanış, ifadeyi SATIRLARA bölünce sabit sanılıyordu.
    SPLIT_LINES = {
        "const ctor call split": ("    UiCopy", "    ('a', 'b'),"),
        "collection-if split": ("    if", "    (flag)", "    'a',"),
        "index split": ("    xs", "    [0],"),
        "closure with loop": ("    ()", "    {", "      while", "      (true)", "      {", "      }", "    },"),
        "spread call split": ("    ...f", "    (1),"),
        "map value call split": ("    'a': g", "    (1),"),
        "is split": ("    a", "    is", "    b,"),
        "await alone": ("    await", "    f,"),
        "call after name": ("    foo", "    (1),"),
        "index after name": ("    foo", "    [1],"),
        "record then record": ("    (1)", "    (2),"),
        "string then call": ("    'a'", "    (1),"),
        "member then call": ("    Foo.bar", "    (1),"),
        "empty call then block": ("    ()", "    {", "    },"),
        "string then name": ("    'a'", "    b,"),
        "name then name": ("    a", "    b,"),
        "name then string": ("    a", "    'b',"),
        "closer then open": ("    (1)", "    [2],"),
        "hidden by CR": ("    'a', // c\r    evil(),",),
        "keyword alone": ("    in", "    xs,"),
        "else alone": ("    else", "    'a',"),
    }

    def test_split_line_forms_do_not_look_const_and_close_the_rule(self):
        for name, inner in self.SPLIT_LINES.items():
            text = self.in_list(*inner)
            self.assertFalse(cc.const_text_file(text), name)
            code, msg = self.run_copy(text)
            self.assertEqual(code, 1, name)
            self.assertNotIn("sabit metin dosyası", msg, name)

    def test_genuine_multiline_const_forms_stay_recognized(self):
        ok = {
            "records on lines": ("    (", "      'a',", "      'b',", "    ),", "    ('c', 'd'),"),
            "strings adjacent across lines": ("    ('a'", "     'b', 'c'),"),
            "last element without comma": ("    a,", "    ...l"),
            "nested list": ("    [", "      'a',", "    ],", "    [],"),
            "map entries": ("    {", "      'k': 'v',", "      'k2': a,", "    },"),
            "comment lines inside": ("    // note", "    a, // tail", "    // more", "    'b',"),
            "numbers": ("    1,", "    -2,", "    3.5,"),
        }
        for name, inner in ok.items():
            self.assertTrue(cc.const_text_file(self.in_list(*inner)), name)

    def test_git_show_head_really_runs_and_fails_closed(self):
        # Gözden geçiren (tur 2): newline= anahtarı git_show_head'i her çağrıda çökertiyordu ve hiçbir test gerçek
        # çağrı yapmıyordu. Burada GERÇEK git show çalışır (testin kendi dosyası HEAD'de var).
        here = Path(__file__).resolve().parent
        text = subprocess.run(["git", "-C", str(here), "ls-files", "--error-unmatch", "check_coverage.py"],
                              capture_output=True, text=True, check=False)
        self.assertEqual(text.returncode, 0, "önkoşul: tools/check_coverage.py izleniyor")
        old = Path.cwd()
        try:
            os.chdir(here.parent)
            got = cc.git_show_head("tools/check_coverage.py")
            self.assertIsInstance(got, str)
            self.assertIn("def git_show_head", got)
            self.assertIsNone(cc.git_show_head("tools/yok_boyle_bir_dosya.dart"))
        finally:
            os.chdir(old)

    # OST-235: "sabit metin dosyası" kuralının (OST-231) lib/ ANLIK GÖRÜNTÜSÜ. Bir dosya sabitlikten çıkarsa (örn. içine
    # yöntem eklenirse) ya da yeni sabit dosya girerse bu test KIRMIZI olur ve liste değişikliği PR'da gözle görülür;
    # kuralı gevşeten ya da yanlışlıkla genişleten bir değişiklik de burada yakalanır.
    CONST_TEXT_FILES = (
        "lib/app/account_removal/account_removal_copy.dart",
        "lib/app/correction/correction_copy.dart",
        "lib/app/course/ear_weak_points_copy.dart",
        "lib/app/crash_report/crash_report_copy.dart",
        "lib/app/device_accuracy_copy.dart",
        "lib/app/drill/drill_copy.dart",
        "lib/app/family/family_plan_copy.dart",
        "lib/app/first_minutes/first_minutes_copy.dart",
        "lib/app/membership_copy.dart",
        "lib/app/midi/midi_keyboard_copy.dart",
        "lib/app/parental_consent/parental_consent_copy.dart",
        "lib/app/piano/piano_copy.dart",
        "lib/app/practice/camera/camera_lesson_copy.dart",
        "lib/app/practice/loop/ghost_screen_copy.dart",
        "lib/app/practice/loop/listen_try_fix_copy.dart",
        "lib/app/practice/loop/practice_pause_copy.dart",
        "lib/app/practice/loop/practice_rhythm_copy.dart",
        "lib/app/practice/loop/reference_copy.dart",
        "lib/app/practice/loop/tempo_ladder_copy.dart",
        "lib/app/practice/loop/v1_paywall_copy.dart",
        "lib/app/practice/own_recording/own_recording_copy.dart",
        "lib/app/practice/setup/mic_health_copy.dart",
        "lib/app/retention/retention_copy.dart",
        "lib/app/screens/settings_copy.dart",
        "lib/app/screens/v1_home_copy.dart",
        "lib/app/stage/stage_copy.dart",
        "lib/app/sync/progress_sync_copy.dart",
        "lib/app/test_flow/test_flow_copy.dart",
        "lib/app/tuner/tuner_copy.dart",
        "lib/app/usage_events/usage_event_copy.dart",
        "lib/app/voice/voice_copy.dart",
        "lib/app/voice/voice_parts_copy.dart",
    )

    @staticmethod
    def const_text_files_under(root):
        """`root/lib` altındaki `.dart` dosyalarından `const_text_file` True verenler (depo köküne göre, sıralı)."""
        root = Path(root)
        return sorted(
            p.relative_to(root).as_posix()
            for p in (root / "lib").rglob("*.dart")
            if cc.const_text_file(p.read_text(encoding="utf-8", errors="replace"))
        )

    def test_const_text_file_snapshot_of_lib_matches_the_expected_list(self):
        root = Path(__file__).resolve().parent.parent
        got = self.const_text_files_under(root)
        want = sorted(self.CONST_TEXT_FILES)
        self.assertEqual(
            got, want,
            f"sabit metin dosyası listesi değişti. Eklenen: {sorted(set(got) - set(want))} · "
            f"çıkan: {sorted(set(want) - set(got))}. Kasıtlıysa CONST_TEXT_FILES'ı güncelle ve yeni dosyanın YALNIZ "
            f"sabit metin taşıdığını PR'da göster; kasıtsızsa kuralı bozan (ya da dosyayı sabitlikten çıkaran) "
            f"değişikliği düzelt.")

    def test_snapshot_helper_sees_a_file_leave_and_a_file_join_in_a_scratch_tree(self):
        # Sabotaj GERÇEK lib/ üzerinde değil, geçici ağaçta: dosya sabitlikten çıkınca listeden düşer, yeni salt-metin
        # dosya girince listeye eklenir (anlık görüntü testinin kırmızı vermesinin dayanağı).
        text = "abstract final class C {\n  static const String a = 'x';\n}\n"
        with tempfile.TemporaryDirectory() as d:
            lib = Path(d) / "lib" / "app"
            lib.mkdir(parents=True)
            (lib / "one_copy.dart").write_text(text, encoding="utf-8")
            (lib / "two_copy.dart").write_text(text, encoding="utf-8")
            self.assertEqual(self.const_text_files_under(d), ["lib/app/one_copy.dart", "lib/app/two_copy.dart"])
            (lib / "two_copy.dart").write_text(
                text.replace("}\n", "  String get g => 'y';\n}\n"), encoding="utf-8")
            self.assertEqual(self.const_text_files_under(d), ["lib/app/one_copy.dart"], "yöntem eklenince düşer")
            (lib / "three_copy.dart").write_text(text, encoding="utf-8")
            self.assertEqual(self.const_text_files_under(d),
                             ["lib/app/one_copy.dart", "lib/app/three_copy.dart"], "yeni salt-metin dosya girer")
            self.assertEqual(self.const_text_files_under(Path(d) / "yok"), [], "lib yoksa boş (çökmez)")

    def test_same_line_open_bracket_arms_are_each_rejected(self):
        for body in ("    a {1},", "    a [1],", "    a (1),", "    'a' {1},", "    ) (1),"):
            self.assertFalse(cc.const_text_file(self.in_list(body)), body)

    def test_remaining_hardening_cases(self):
        self.assertFalse(cc.const_text_file(self.COPY.replace("}\n", "", 1)[: -2]), "kapanmayan sınıf")
        self.assertFalse(cc.const_text_file(self.COPY.replace("static const int max = 3;", "static const int max = a..b;")))
        self.assertFalse(cc.const_text_file(self.COPY.replace("static const int max = 3;", "static const double max = .5;")))
        self.assertFalse(cc.const_text_file(self.COPY.replace("static const int max = 3;", "static const int max = -a;")))
        self.assertFalse(cc.const_text_file(self.COPY.replace("static const int max = 3;", "static const int max = 0x1F;")))
        self.assertFalse(cc.const_text_file(self.COPY.replace("static const int max = 3;", "static const int max = a.b;")))
        self.assertFalse(cc.const_text_file(self.in_list("    ...", "    a,")), "yayma yalnız tanımlayıcıyla")
        self.assertFalse(cc.const_text_file(self.in_list("    ...(a),")), "yayma çağrı/ifade ile")
        self.assertFalse(cc.const_text_file(self.COPY.replace("  /// Mic body.\n", "  /// Mic body.\n  class Inner {\n  }\n")),
                         "iç içe sınıf")
        self.assertFalse(cc.const_text_file(self.COPY.replace("  static const int max = 3;", "  const int max = 3;")),
                         "sınıf içinde static'siz const")
        self.assertTrue(cc.const_text_file("const String top = 'a';\n"), "üst düzey const static istemez")

    def test_const_file_recognizer_accepts_only_the_recognized_shapes(self):
        self.assertTrue(cc.const_text_file(self.COPY))
        self.assertFalse(cc.const_text_file(""), "boş dosya taranacak şey değil")
        self.assertFalse(cc.const_text_file("// yalnız yorum\n"), "kod barındırmayan dosyada kural gereksiz")

    def test_mixed_file_const_plus_one_method_counts_every_non_trivial_line(self):
        text = self.with_line("  String g() => 'a';")
        code, msg = self.run_copy(text)
        self.assertEqual(code, 1)
        n = sum(1 for ln in text.split("\n") if ln and not cc._NON_CODE.match(ln))
        self.assertIn(f"0/{n}", msg)
        self.assertNotIn("sabit metin dosyası", msg)

    def test_the_whole_file_decides_not_only_the_added_lines(self):
        # Diff yalnız iki sabit satır ekliyor; ama dosyanın başka yerinde yöntem var → kural kapalı.
        text = self.with_line("  String g() => 'a';")
        lines = text.split("\n")
        i = lines.index("  static const int max = 3;") + 1
        diff = self.added(self.COPY_PATH, lines[i - 2:i], start=i - 1)
        code, msg = self.run_copy(text, diff=diff)
        self.assertEqual(code, 1)
        self.assertNotIn("sabit metin dosyası", msg)
        # Aynı diff, dosya tamamen sabitken: kural açık.
        diff = self.added(self.COPY_PATH, self.COPY.split("\n")[11:13], start=12)
        code, msg = self.run_copy(self.COPY, diff=diff)
        self.assertEqual(code, 0, msg)
        self.assertIn("sabit metin dosyası", msg)

    def test_file_with_lcov_record_is_checked_the_old_way(self):
        lcov = f"SF:{self.COPY_PATH}\nDA:6,0\nend_of_record\n"
        code, msg = self.run_copy(self.COPY, lcov=lcov)
        self.assertEqual(code, 1)
        self.assertIn("0/1", msg)
        self.assertNotIn("sabit metin dosyası", msg)

    def test_unreadable_source_keeps_the_old_fail_closed_behaviour(self):
        diff = self.whole_file_diff(self.COPY_PATH, self.COPY)
        lc = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"
        self.assertEqual(cc.diff_coverage(lc, diff, "lib/", ".", 80.0)[0], 1)  # kaynak verilmedi
        self.assertEqual(cc.diff_coverage(lc, diff, "lib/", ".", 80.0, source=lambda p: None)[0], 1)

    def test_const_rule_does_not_touch_the_message_id_map_rule_or_other_files(self):
        d = (self.added(self.MAP_PATH, [self.ID_ENTRY, self.PH_ENTRY])
             + self.whole_file_diff(self.COPY_PATH, self.COPY))
        lc = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0, source={self.COPY_PATH: self.COPY}.get)
        self.assertEqual(code, 0, msg)
        self.assertIn("app_message_ids.dart: 2 harita satırı kod sayılmadı", msg)
        self.assertIn(f"sabit metin dosyası {self.COPY_PATH}: ", msg)
        # Harita yolu ayrı kural: aynı kaynak sağlansa da sabit-dosya tanıyıcısı onu yutmaz.
        d = self.added(self.MAP_PATH, ["void f() {}"])
        src = {self.MAP_PATH: "void f() {}\n"}.get
        self.assertEqual(cc.diff_coverage(lc, d, "lib/", ".", 80.0, source=src)[0], 1)

    def test_const_rule_names_every_file_it_applied_to(self):
        other = "lib/app/stage/stage_copy.dart"
        d = (self.whole_file_diff(self.COPY_PATH, self.COPY) + self.whole_file_diff(other, self.COPY))
        lc = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0, source={self.COPY_PATH: self.COPY, other: self.COPY}.get)
        self.assertEqual(code, 0, msg)
        self.assertIn(f"{self.COPY_PATH}: ", msg)
        self.assertIn(f"{other}: ", msg)

    def test_const_rule_note_is_printed_when_the_gate_is_red_for_another_file(self):
        d = self.whole_file_diff(self.COPY_PATH, self.COPY) + self.added("lib/b.dart", ["x();"], start=1)
        lc = "SF:lib/b.dart\nDA:1,0\nend_of_record\n"
        code, msg = cc.diff_coverage(lc, d, "lib/", ".", 80.0, source={self.COPY_PATH: self.COPY}.get)
        self.assertEqual(code, 1)
        self.assertIn("lib/b.dart", msg)
        self.assertIn("sabit metin dosyası", msg)

    # K-144 (3): yalnız köprü klasöründeki (lib/src/rust/) VE dosya başında üretilmiş başlığı taşıyan dosyanın
    # satırları sayılmaz; iki koşul birlikte. Atlanan dosya ve satır sayısı her çıktıda yazılır.
    BRIDGE_PATH = "lib/src/rust/api.dart"
    GEN = ("// This file is automatically generated, so please do not edit it.\n"
           "// @generated by `flutter_rust_bridge`@ 2.13.0.\n\n"
           "// coverage:ignore-file\n\n"
           "void f() {\n  g();\n}\n")  # kod satırı: `void f() {`, `  g();` → 2
    PLAIN = "void f() {\n  g();\n}\n"
    OTHER_LC = "SF:lib/other.dart\nDA:1,1\nend_of_record\n"

    def run_bridge(self, path, text, lcov=None, extra_diff=""):
        diff = self.whole_file_diff(path, text) + extra_diff
        return cc.diff_coverage(lcov or self.OTHER_LC, diff, "lib/", ".", 80.0, source={path: text}.get)

    def test_bridge_a_generated_file_in_bridge_folder_is_skipped_and_counted_in_output(self):
        code, msg = self.run_bridge(self.BRIDGE_PATH, self.GEN)
        self.assertEqual(code, 0, msg)
        self.assertIn("üretilmiş köprü: 1 dosya, 2 satır sayılmadı", msg)
        self.assertIn(f"{self.BRIDGE_PATH} 2", msg)

    def test_bridge_b_file_without_header_in_bridge_folder_is_counted(self):
        code, msg = self.run_bridge("lib/src/rust/hand.dart", self.PLAIN)
        self.assertEqual(code, 1, msg)
        self.assertIn("lib/src/rust/hand.dart 0/2", msg)
        self.assertIn("üretilmiş köprü: 0 dosya, 0 satır sayılmadı", msg)

    def test_bridge_c_generated_header_outside_bridge_folder_is_counted(self):
        for path in ("lib/app/api.dart", "lib/src/rust_x/api.dart", "lib/src/api.dart"):
            code, msg = self.run_bridge(path, self.GEN)
            self.assertEqual(code, 1, (path, msg))
            self.assertIn(f"{path} 0/2", msg)
            self.assertIn("üretilmiş köprü: 0 dosya, 0 satır sayılmadı", msg)
        # Paket kökünde (packages/p/lib/src/rust/) da kural yok: köprü klasörü yalnız depo kökündeki lib/src/rust/.
        path = "packages/p/lib/src/rust/api.dart"
        diff = self.whole_file_diff(path, self.GEN)
        code, msg = cc.diff_coverage("SF:lib/z.dart\nDA:1,1\nend_of_record\n", diff, "lib/", "packages/p", 80.0,
                                     source={path: self.GEN}.get)
        self.assertEqual(code, 1, msg)
        self.assertIn("üretilmiş köprü: 0 dosya, 0 satır sayılmadı", msg)

    def test_bridge_header_must_be_at_the_start_of_the_file(self):
        late = self.PLAIN + "\n" * 12 + "// @generated by `flutter_rust_bridge`@ 2.13.0.\n"
        code, msg = self.run_bridge(self.BRIDGE_PATH, late)
        self.assertEqual(code, 1, msg)
        self.assertIn("üretilmiş köprü: 0 dosya, 0 satır sayılmadı", msg)

    def test_bridge_rule_is_closed_without_source(self):
        diff = self.whole_file_diff(self.BRIDGE_PATH, self.GEN)
        for src in (None, lambda p: None):
            code, msg = cc.diff_coverage(self.OTHER_LC, diff, "lib/", ".", 80.0, source=src)
            self.assertEqual(code, 1, msg)
            self.assertIn("üretilmiş köprü: 0 dosya, 0 satır sayılmadı", msg)

    def test_bridge_note_is_in_every_output(self):
        # Yeşil (başka dosya kapsanmış), kırmızı (başka dosya kapsanmamış) ve "değişen satır yok" çıktılarında.
        ok = self.added("lib/b.dart", ["x();"], start=1)
        code, msg = self.run_bridge(self.BRIDGE_PATH, self.GEN, lcov="SF:lib/b.dart\nDA:1,1\nend_of_record\n",
                                    extra_diff=ok)
        self.assertEqual(code, 0, msg)
        self.assertIn("üretilmiş köprü: 1 dosya, 2 satır sayılmadı", msg)
        code, msg = self.run_bridge(self.BRIDGE_PATH, self.GEN, lcov="SF:lib/b.dart\nDA:1,0\nend_of_record\n",
                                    extra_diff=ok)
        self.assertEqual(code, 1, msg)
        self.assertIn("lib/b.dart", msg)
        self.assertIn("üretilmiş köprü: 1 dosya, 2 satır sayılmadı", msg)
        code, msg = cc.diff_coverage(self.OTHER_LC, "", "lib/", ".", 80.0)
        self.assertEqual(code, 0, msg)
        self.assertIn("üretilmiş köprü: 0 dosya, 0 satır sayılmadı", msg)

    def test_bridge_rule_matches_the_coverage_ignore_guard_definition(self):
        import check_coverage_ignore as cci
        self.assertEqual(cc._GENERATED_PATHS, cci.ALLOWED_PATHS)
        self.assertIs(cc.generated_entry, cci.generated_entry)

    # O2-018 (kurucu kararı §11/9): tipli liste. El yazısı dosya üretilmiş başlığı taklit etse de listede değilse
    # sayılır; listedeki yolda başlıksız içerik de sayılır. Gerçek kaynak kapsamı düşmez.
    def test_o2_018_hand_written_file_with_fake_header_cannot_hide_in_bridge_folder(self):
        for path in ("lib/src/rust/hand.dart", "lib/src/rust/api/extra.dart", "lib/src/rust/frb_generated.web.dart"):
            code, msg = self.run_bridge(path, self.GEN)
            self.assertEqual(code, 1, (path, msg))
            self.assertIn(f"{path} 0/2", msg)
            self.assertIn("üretilmiş köprü: 0 dosya, 0 satır sayılmadı", msg)

    def test_o2_018_listed_path_without_header_is_counted(self):
        for path in sorted(cc._GENERATED_PATHS):
            code, msg = self.run_bridge(path, self.PLAIN)
            self.assertEqual(code, 1, (path, msg))
            self.assertIn(f"{path} 0/2", msg)

    def test_o2_018_every_listed_path_is_skipped_with_its_header(self):
        for path in sorted(cc._GENERATED_PATHS):
            code, msg = self.run_bridge(path, self.GEN)
            self.assertEqual(code, 0, (path, msg))
            self.assertIn(f"üretilmiş köprü: 1 dosya, 2 satır sayılmadı [{path} 2]", msg)

    def test_o2_018_hidden_lines_in_a_mixed_diff_do_not_raise_real_source_coverage(self):
        # Köprü satırları sayılmaz ama el yazısı dosyanın oranı aynen kalır (pay da payda da değişmez).
        hand = self.added("lib/b.dart", ["x();", "y();"], start=1)
        lc = "SF:lib/b.dart\nDA:1,1\nDA:2,0\nend_of_record\n"
        alone = cc.diff_coverage(lc, hand, "lib/", ".", 80.0)
        mixed = self.run_bridge(self.BRIDGE_PATH, self.GEN, lcov=lc, extra_diff=hand)
        for code, msg in (alone, mixed):
            self.assertEqual(code, 1, msg)
            self.assertIn("%50.00 < %80.00 (1/2 satır)", msg)
        self.assertIn("üretilmiş köprü: 1 dosya, 2 satır sayılmadı", mixed[1])

    def test_diff_coverage_maps_package_root_and_ignores_other_paths(self):
        d = ("diff --git a/packages/p/lib/a.dart b/packages/p/lib/a.dart\n"
             "--- a/packages/p/lib/a.dart\n+++ b/packages/p/lib/a.dart\n@@ -0,0 +1 @@\n+x();\n"
             "diff --git a/lib/b.dart b/lib/b.dart\n--- a/lib/b.dart\n+++ b/lib/b.dart\n@@ -0,0 +1 @@\n+y();\n"
             "diff --git a/packages/p/test/t.dart b/packages/p/test/t.dart\n"
             "--- a/packages/p/test/t.dart\n+++ b/packages/p/test/t.dart\n@@ -0,0 +1 @@\n+z();\n")
        lc = "SF:lib/a.dart\nDA:1,0\nend_of_record\n"
        self.assertEqual(cc.diff_coverage(lc, d, "lib/", "packages/p", 80.0)[0], 1)  # yalnız p/lib/a.dart
        lc_ok = "SF:lib/a.dart\nDA:1,1\nend_of_record\n"
        self.assertEqual(cc.diff_coverage(lc_ok, d, "lib/", "packages/p", 80.0)[0], 0)

    def test_diff_coverage_only_counts_dart_files(self):
        d = ("diff --git a/lib/a.dart b/lib/a.dart\n--- a/lib/a.dart\n+++ b/lib/a.dart\n@@ -0,0 +1 @@\n+x();\n"
             "diff --git a/lib/data.json b/lib/data.json\n--- a/lib/data.json\n+++ b/lib/data.json\n"
             "@@ -0,0 +1 @@\n+{}\n")
        # data.json lcov'da yok ama .dart değil: sayılmaz; a.dart kapsanmış → yeşil.
        self.assertEqual(cc.diff_coverage("SF:lib/a.dart\nDA:1,1\nend_of_record\n", d, "lib/", ".", 80.0)[0], 0)

    def test_diff_coverage_app_root_does_not_swallow_package_paths(self):
        d = ("diff --git a/packages/p/lib/a.dart b/packages/p/lib/a.dart\n"
             "--- a/packages/p/lib/a.dart\n+++ b/packages/p/lib/a.dart\n@@ -0,0 +1 @@\n+x();\n")
        # app kökü ".": packages/ altı app'in `lib/` önekine girmez (lcov'da kaydı yok diye KIRMIZI olmaz).
        self.assertEqual(cc.diff_coverage("SF:lib/other.dart\nDA:1,1\nend_of_record\n", d, "lib/", ".", 80.0)[0], 0)

    def test_parse_diff_handles_quoted_paths_and_hunk_body_that_looks_like_headers(self):
        d = ('diff --git "a/lib/a b.dart" "b/lib/a b.dart"\n--- "a/lib/a b.dart"\n+++ "b/lib/a b.dart"\n'
             "@@ -0,0 +1,2 @@\n+++ not a header\n+@@ -1 +1 @@ not a hunk\n")
        self.assertEqual(cc.parse_diff_added(d), {"lib/a b.dart": [1, 2]})

    def test_git_diff_pins_prefixes_and_quoting_against_user_git_config(self):
        import unittest.mock as mock
        with mock.patch.object(cc.subprocess, "run") as run:
            run.return_value = mock.Mock(returncode=0, stdout=b"x")
            self.assertEqual(cc.git_diff("origin/main", "."), "x")
        cmd = run.call_args[0][0]
        self.assertIn("--src-prefix=a/", cmd)
        self.assertIn("--dst-prefix=b/", cmd)
        self.assertIn("core.quotePath=false", cmd)
        self.assertIn("origin/main...HEAD", cmd)  # üç nokta: merge-base'e göre
        with mock.patch.object(cc.subprocess, "run") as run:
            run.return_value = mock.Mock(returncode=128, stdout="")
            self.assertIsNone(cc.git_diff("origin/yok", "."))  # taban yok → None → 2

    def test_cli_diff_with_non_directory_root_is_not_green(self):
        with tempfile.TemporaryDirectory() as d:
            lcov = Path(d) / "lcov.info"
            lcov.write_text(self.LCOV_A, encoding="utf-8")
            floor = Path(d) / "floor.json"
            floor.write_text(json.dumps({"targets": {"t": {
                "floor": 10.0, "prefix": "lib/", "root": "packages/yok-boyle-paket"}}}), encoding="utf-8")
            old_floor, old_git = cc.FLOOR_FILE, cc.git_diff
            cc.FLOOR_FILE = floor
            cc.git_diff = lambda ref, path: ""  # git "başarılı ama boş" derse bile yanlış kök yeşil vermez
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(cc.main(["check_coverage.py", "t", str(lcov), "--diff", "origin/main"]), 2)
            finally:
                cc.FLOOR_FILE, cc.git_diff = old_floor, old_git

    def test_cli_base_and_diff_flags_work_together(self):
        with tempfile.TemporaryDirectory() as d:
            lcov, base = Path(d) / "lcov.info", Path(d) / "base.info"
            lcov.write_text("SF:lib/a.dart\nDA:4,1\nDA:5,1\nDA:6,0\nLF:3\nLH:2\nend_of_record\n", encoding="utf-8")
            base.write_text("SF:lib/a.dart\nLF:3\nLH:2\nend_of_record\n", encoding="utf-8")
            floor = Path(d) / "floor.json"
            floor.write_text(json.dumps({"targets": {"t": {
                "floor": 10.0, "prefix": "lib/", "root": "."}}}), encoding="utf-8")
            old_floor, old_git = cc.FLOOR_FILE, cc.git_diff
            cc.FLOOR_FILE = floor
            cc.git_diff = lambda ref, path: self.DIFF.replace("+22 @@", "+4 @@")  # a.dart 4,5,6 + 4
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(cc.main(["check_coverage.py", "t", str(lcov),
                                              "--base", str(base), "--diff", "origin/main"]), 1)  # 2/3 < %80
                    self.assertEqual(cc.main(["check_coverage.py", "t", str(lcov),
                                              "--diff", "origin/main", "--base", str(base)]), 1)  # sıra önemsiz
            finally:
                cc.FLOOR_FILE, cc.git_diff = old_floor, old_git

    def test_cli_diff_flag_runs_gate_and_is_fail_closed_on_git_failure(self):
        with tempfile.TemporaryDirectory() as d:
            lcov = Path(d) / "lcov.info"
            lcov.write_text(self.LCOV_A, encoding="utf-8")
            floor = Path(d) / "floor.json"
            floor.write_text(json.dumps({"targets": {"t": {
                "floor": 10.0, "minimum": 10.0, "prefix": "lib/", "root": "."}}}), encoding="utf-8")
            old_floor, old_git = cc.FLOOR_FILE, cc.git_diff
            cc.FLOOR_FILE = floor
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    cc.git_diff = lambda ref, path: self.DIFF
                    self.assertEqual(cc.main(["check_coverage.py", "t", str(lcov), "--diff", "origin/main"]), 1)
                    cc.git_diff = lambda ref, path: None  # git başarısız → ölçülemedi
                    self.assertEqual(cc.main(["check_coverage.py", "t", str(lcov), "--diff", "origin/main"]), 2)
                    # --diff olmadan aynı girdi yeşil (taban kuralı değişmedi)
                    self.assertEqual(cc.main(["check_coverage.py", "t", str(lcov)]), 0)
            finally:
                cc.FLOOR_FILE, cc.git_diff = old_floor, old_git



class DamagedLcovTest(unittest.TestCase):
    """O2-100: bozuk ya da kesik lcov ölçülmez; ölçülseydi eksik satırla yanlış oran verirdi."""

    GOOD = "SF:lib/a.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n"

    def test_whole_records_are_not_damaged(self):
        for text in ("", self.GOOD, self.GOOD * 2, "TN:\n" + self.GOOD, self.GOOD.replace("DA:1,1", "DA:1,1,hash"),
                     "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\n"):
            with self.subTest(text=text):
                self.assertIsNone(cc.lcov_damage(text))

    def test_each_kind_of_damage_stops_the_measurement_with_a_reason(self):
        good = self.GOOD
        cases = (
            (good.replace("end_of_record\n", ""), "dosya kesilmiş"),
            (good.replace("end_of_record\n", "") + good, "kapanmamış"),
            (good.replace("DA:2,0\n", ""), "tutmuyor"),
            (good.replace("LF:2", "LF:1"), "tutmuyor"),
            (good.replace("DA:2,0", "DA:2"), "DA satırı okunamıyor"),
            (good.replace("LH:1", "LH:"), "LH sayısı okunamıyor"),
            (good.replace("LH:1\n", ""), "LF ya da LH yok"),
            ("DA:1,1\n" + good, "SF kaydı açılmadan"),
            ("SF:lib/a.dart\nLF:1\nLH:9\nend_of_record\n", "LF'den büyük"),
            (good.replace("lib/a.dart", ""), "dosya adı yok"),
            (good.replace("DA:1,1", "DA:1," + "9" * 5000), "DA satırı okunamıyor"),
            (good.replace("a.dart", "\ufffd.dart"), "UTF-8"),
        )
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "lcov.info"
            for text, needle in cases:
                with self.subTest(needle=needle):
                    self.assertIn(needle, cc.lcov_damage(text) or "")
                    path.write_text(text, encoding="utf-8")
                    out = io.StringIO()
                    with contextlib.redirect_stdout(out):
                        code = cc.main(["check_coverage.py", "app", str(path)])
                    self.assertEqual(code, 2)
                    self.assertIn("lcov dosyası bozuk", out.getvalue())


if __name__ == '__main__':
    unittest.main()
