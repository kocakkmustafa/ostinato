"""check_coverage: taban altı kırmızı, ölçülemeyen yeşil sayılmaz, taban dosyası sağlam."""

import contextlib
import io
import json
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

    def test_posture_floor_is_the_measured_73_of_98_and_72_is_red(self):
        # Kaynak: Denetim Kod §3, duruş paketi 73/98 = %74,4898 (taban 74,48: aşağı kesim; '%74,5' yukarı
        # yuvarlamaydı ve ölçümün kendisini kırmızı yapardı; eşik düşürme değil).
        t = cc.load_targets()
        at = "SF:lib/x.dart\nLF:98\nLH:73\nend_of_record\n"
        lost = "SF:lib/x.dart\nLF:98\nLH:72\nend_of_record\n"
        self.assertEqual(cc.check("ostinato_posture", at, t)[0], 0)
        self.assertEqual(cc.check("ostinato_posture", lost, t)[0], 1)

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


if __name__ == '__main__':
    unittest.main()
