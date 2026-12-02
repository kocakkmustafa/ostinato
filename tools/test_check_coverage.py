"""check_coverage: taban altı kırmızı, ölçülemeyen yeşil sayılmaz, taban dosyası sağlam."""

import contextlib
import io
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
        self.assertGreaterEqual(t['app']['floor'], 91.76)
        self.assertGreaterEqual(t['ostinato_audio']['floor'], 94.18)
        self.assertGreaterEqual(t['ostinato_posture']['floor'], 74.48)

    def test_audio_floor_is_the_measured_1683_of_1787_and_one_line_less_is_red(self):
        t = cc.load_targets()
        at = "SF:lib/x.dart\nLF:1787\nLH:1683\nend_of_record\n"
        lost = "SF:lib/x.dart\nLF:1787\nLH:1682\nend_of_record\n"
        self.assertEqual(cc.check("ostinato_audio", at, t)[0], 0)
        self.assertEqual(cc.check("ostinato_audio", lost, t)[0], 1)

    def test_app_floor_is_the_measured_17296_of_18844_minus_noise_and_lower_is_red(self):
        # Kaynak: OST-071 sonrası yerel ölçüm (main@10d347f + B8 silmesi), 17296/18844 = %91,7852; taban
        # aşağı kesim 91,78 − 0,02 gürültü payı = 91,76 (Yönetim 2026-12-02; Kalite OST-147 belirlenimciliği
        # kurunca pay kalkar). Önceki 17999/19655 = %91,57 B8 silmesinden önceydi (silinen 12 dosyanın
        # %93,9'u kapsanıyordu). 18844 satırda 91,76'yı tutan en az isabet 17292 (%91,7639); bir satır az
        # (17291 = %91,7586) KIRMIZI.
        t = cc.load_targets()
        at = "SF:lib/x.dart\nLF:18844\nLH:17296\nend_of_record\n"
        edge = "SF:lib/x.dart\nLF:18844\nLH:17292\nend_of_record\n"  # taban üstü son satır
        low = "SF:lib/x.dart\nLF:18844\nLH:17291\nend_of_record\n"  # tabandan 1 satır az
        self.assertEqual(cc.check("app", at, t)[0], 0)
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
