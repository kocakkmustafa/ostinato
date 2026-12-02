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
        ):
            self.assertTrue(produces(src), src)

    def test_a_real_producer_in_the_shell_turns_the_sweep_red(self):
        # Süpürme düzeyinde sabotaj: kabuğa gerçek bir yazım eklenmiş gibi.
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
