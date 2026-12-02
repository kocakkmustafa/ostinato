"""Regression for optional guitar observer versus legacy posture setup refs.

OST-143: üretici deseni OKUMA ile YAZMAYI ayırır; yol muafiyet listesi (`excludedProducerPaths`)
YOKTUR. Gerçek ağaç temiz olmalı, gerçek bir `setup.roomFloorDb` üreticisi (yazım) doğarsa kırmızı,
ve Ses'in `hearing`/tuner okuma-yazma kodu üretici SAYILMAMALI.
"""
import re
import unittest

import validate_references as refs

SPEC = refs.RUNTIME_REFS['setup.roomFloorDb']


def produces(src):
    return bool(re.search(SPEC['producerPattern'], refs.strip_dart_comments(src)))


class ReferenceScopeTests(unittest.TestCase):
    def test_real_tree_is_clean_and_ref_stays_blocked(self):
        self.assertEqual(SPEC['status'], 'blocked')
        self.assertEqual(refs.sweep(), [])

    def test_no_path_exemption_list_exists(self):
        # Muafiyet listesi geri GELMEZ: hassasiyet desendedir.
        self.assertNotIn('excludedProducerPaths', SPEC)
        self.assertNotIn('separateProducerReason', SPEC)

    def test_reads_aliases_and_foreign_writes_are_not_producers(self):
        # Ses #144'te `roomFloorDb` OKUYAN ipucu kodu üretici sayıldı; bunlar üretici DEĞİL.
        for src in (
            "if (hearing.roomFloorDb == null && b >= x) {}",
            "final r = Report(roomFloorDb: hearing.roomFloorDb);",
            "double? get floorDb => roomFloorDb;",
            "final floor = roomFloorDb ?? -60;",
            "hearing.roomFloorDb = HearingMonitor.floorOf(levels);",  # başka alıcıya yazım
            "verifier.measure(samples, sampleRate: r, roomFloorDb: floor);",
            "final v = setup.roomFloorDb;",
            "if (setup.roomFloorDb == null) return;",
            "// setup.roomFloorDb = 3;  (yorum)",
        ):
            self.assertFalse(produces(src), src)

    def test_real_setup_producers_are_detected(self):
        # Sabotaj ikizleri: gerçek bir üretici doğarsa kayıt bayat sayılır (KIRMIZI).
        for src in (
            "setup.roomFloorDb = measured;",
            "setupState.roomFloorDb = f();",
            "setup['roomFloorDb'] = measured;",
            "final m = {'setup.roomFloorDb': measured};",
            "final s = SetupMeasurements(roomFloorDb: measured);",
            # Gözden geçiren (2026-12-02) yanlış-negatif örnekleri:
            "_setup.roomFloorDb = x;",
            "setup?.roomFloorDb = x;",
            "setup!.roomFloorDb = x;",
            "setup.roomFloorDb ??= x;",
            "setup..roomFloorDb = x;",
            "setup = setup.copyWith(roomFloorDb: x);",
            "final s = PostureSetup(roomFloorDb: x);",
            "SetupMeasurements(a: f(), roomFloorDb: x);",
            "lastSetup.roomFloorDb = x;",
            "setup?['roomFloorDb'] = x;",
        ):
            self.assertTrue(produces(src), src)

    def test_other_receivers_and_separate_statements_are_not_producers(self):
        for src in (
            "final v = setup?.roomFloorDb ?? 0;",
            "x = hearing.copyWith(roomFloorDb: y);",
            "final s = SetupMeasurements(a: 1); final r = Report(roomFloorDb: z);",
        ):
            self.assertFalse(produces(src), src)

    def test_pattern_is_linear_bounded_on_adversarial_shell_text(self):
        # `;`sız dev üretilmiş veri (ör. çok sayıda `FooSetup(...)`) CI kapısını ASMAMALI (ReDoS):
        # sınırsız niceleyicilerle 128 KB ≈ 35 sn sürüyordu; sınırlı desen < 1 sn.
        import time
        for src in ("FooSetup(a: 1),\n" * 8000, "Setup" * 4000 + "("):
            t0 = time.monotonic()
            re.search(SPEC['producerPattern'], src)
            self.assertLess(time.monotonic() - t0, 2.0)

    def test_a_real_producer_in_shell_text_matches_the_pattern(self):
        # Kabuk metni düzeyinde sabotaj: lib/ ağacına gerçek bir yazım eklenmiş gibi (süpürmenin
        # kendisi göreli `lib/` okur; burada yalnız desenin kabuk birleşimi üzerindeki eşleşmesi sınanır).
        from pathlib import Path
        import tempfile
        import os
        with tempfile.TemporaryDirectory() as d:
            lib = Path(d) / 'lib'
            lib.mkdir()
            (lib / 'x.dart').write_text("void f() { setup.roomFloorDb = 1.0; }\n", encoding='utf-8')
            cwd = os.getcwd()
            os.chdir(d)
            try:
                shell = refs.strip_dart_comments("\n".join(
                    p.read_text(encoding='utf-8') for p in Path('lib').rglob('*.dart')))
            finally:
                os.chdir(cwd)
            self.assertTrue(re.search(SPEC['producerPattern'], shell))


if __name__ == '__main__':
    unittest.main()
