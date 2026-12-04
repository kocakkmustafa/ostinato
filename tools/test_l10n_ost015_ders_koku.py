"""OST-015: "ders" için tek terim kökü. ko = 레슨 (수업 ders anlamında kalmaz); ja = レッスン (rakip 授業/講座 yok);
pt-BR'de karar yalnız belgelenir (bu testte pt-BR beklentisi YOK). Anadil incelemesi YAPILMADI (UNRUN; OST-261 ailesi).
Taban (origin/main, 2026-12-04): ko 수업 143 geçiş / 131 satır (130 mesaj + 1 çoğul alt satırı), ko 레슨 230 geçiş;
ja レッスン 319 satır, 授業/講座 0.
"""
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

KO_ESKI_KOK = "수업"
KO_YENI_KOK = "레슨"
KO_SWAPPED = 143          # 수업 geçişi (131 satır)
KO_LESSON_BEFORE = 230    # 레슨 geçişi (swap öncesi)
KO_LESSON_MIN = KO_LESSON_BEFORE + KO_SWAPPED  # = 373: sonradan eklenen ko metinleri artırabilir, azaltamaz
JA_LESSON_MIN = 319

OTHER = ["ar", "de", "en", "es-419", "fr", "hi", "id", "it", "ja", "pl", "pt-BR", "tr", "zh-Hans"]


def read(p):
    return Path(p).read_text(encoding="utf-8")


class DersKoku(unittest.TestCase):
    def test_ko_rakip_kok_yok(self):
        ko = read(L10N / "ko.json")
        self.assertEqual(ko.count(KO_ESKI_KOK), 0, "ko.json'da ders anlamlı 수업 kalmamalı")

    def test_ko_yeni_kok_sayisi(self):
        ko = read(L10N / "ko.json")
        self.assertGreaterEqual(ko.count(KO_YENI_KOK), KO_LESSON_MIN)

    def test_ko_cogul_alt_satiri(self):
        # {v0} · {v1}분 · 수업 {v2}개  ->  레슨 {v2}개
        ko = read(L10N / "ko.json")
        self.assertIn("{v0} · {v1}분 · 레슨 {v2}개", ko)

    def test_ko_ekler_degismedi(self):
        # 수업 ve 레슨 ikisi de ünsüz sonlu: ek şekilleri aynı kalır; örnek kalıplar
        ko = read(L10N / "ko.json")
        for s in ("레슨으로 돌아가", "레슨을 계속할 수 있습", "레슨처럼", "레슨입니다", "49–50레슨까지"):
            self.assertIn(s, ko, s)

    def test_ja_tek_kok(self):
        ja = read(L10N / "ja.json")
        self.assertEqual(ja.count("授業"), 0)
        self.assertEqual(ja.count("講座"), 0)
        self.assertGreaterEqual(len([l for l in ja.split("\n") if "レッスン" in l]), JA_LESSON_MIN)

    def test_magaza_ve_plist_rakipsiz(self):
        for rel, bad in (
            ("docs/store/listing.ko.json", "수업"),
            ("ios/Runner/ko.lproj/InfoPlist.strings", "수업"),
            ("docs/store/listing.ja.json", "授業"),
            ("ios/Runner/ja.lproj/InfoPlist.strings", "授業"),
        ):
            self.assertNotIn(bad, read(ROOT / rel), rel)

    def test_h48_ko_satir_bicimi(self):
        text = read(L10N / "ko.json")
        self.assertTrue(text.endswith("}\n}\n"))
        for i, line in enumerate(text.split("\n")[:-1], 1):
            self.assertFalse(line.startswith((" ", "\t")), f"ko.json:{i} girinti")
            self.assertNotRegex(line, r'^"[^"]+": ', f"ko.json:{i} ayraç boşluğu")

    def test_diger_13_katalog_ve_tablo_degismedi(self):
        """Yalnız ko.json değişir. origin/main göreli; ref yoksa açık ATLAMA (sessiz geçiş değil)."""
        try:
            subprocess.run(["git", "rev-parse", "--verify", "-q", "origin/main"], cwd=ROOT, check=True,
                           capture_output=True)
        except (subprocess.CalledProcessError, FileNotFoundError):
            self.skipTest("origin/main yok: bu denetim PR'da yerel/CI base ile çalışır (UNRUN)")
        paths = [f"assets/l10n/{t}.json" for t in OTHER] + ["lib/app/app_message_ids.dart"]
        out = subprocess.run(["git", "diff", "--name-only", "origin/main...HEAD", "--", *paths], cwd=ROOT,
                             capture_output=True, text=True, check=True).stdout.strip()
        self.assertEqual(out, "", f"ko dışı katalog/tablo değişmemeli: {out}")


if __name__ == "__main__":
    unittest.main()
