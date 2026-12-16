"""OST-015: "ders" için tek terim kökü. ko = 레슨 (수업 ders anlamında kalmaz); ja = レッスン (rakip 授業/講座 yok);
pt-BR'de karar yalnız belgelenir (bu testte pt-BR beklentisi YOK). Anadil incelemesi YAPILMADI (UNRUN; OST-261 ailesi).

KALICI kurallar (OST-284; run_gates.sh py kümesinde bağlı): ko rakip kök 0 · ja tek kök · mağaza metni ve plist
rakipsiz · H-48 ko satır biçimi · çoğul alt satırı · ko ek şekilleri. SAYIM TABANI YOK: budama (OST-279) sayıyı
meşru olarak düşürür; bu bir kural değildir. OST-015'in tek seferlik kanıtları (sayı tabanları ve "öbür 13 katalog
değişmedi" fark testi) kaldırıldı; izleri #297'de ve git geçmişinde.
Artık risk: çoğul alt satırı ve ek kalıpları testleri belirli metinlere bağlıdır; ileride budama ya da metin değişimi
o kalıpları kaldırırsa test BİLEREK güncellenir.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

KO_ESKI_KOK = "수업"
KO_YENI_KOK = "레슨"


def read(p):
    return Path(p).read_text(encoding="utf-8")


def read_all(tag):
    # YENİ-13: ana katalog + <tag>.<kurs>.json (ders metni kurs dosyalarında)
    return "".join(read(q) for q in [L10N / f"{tag}.json", *sorted(L10N.glob(f"{tag}.*.json"))])


class DersKoku(unittest.TestCase):
    def test_ko_rakip_kok_yok(self):
        ko = read_all("ko")
        self.assertEqual(ko.count(KO_ESKI_KOK), 0, "ko.json'da ders anlamlı 수업 kalmamalı")
        # Varlık denetimi (sayım tabanı DEĞİL): kök tümden kaybolmamalı.
        self.assertGreater(ko.count(KO_YENI_KOK), 0, "ko.json'da 레슨 kökü en az 1 kez geçmeli")

    def test_ko_cogul_alt_satiri(self):
        # {v0} · {v1}분 · 수업 {v2}개  ->  레슨 {v2}개
        ko = read_all("ko")
        self.assertIn("{v0} · {v1}분 · 레슨 {v2}개", ko)

    def test_ko_ekler_degismedi(self):
        # 수업 ve 레슨 ikisi de ünsüz sonlu: ek şekilleri aynı kalır; örnek kalıplar
        ko = read_all("ko")
        for s in ("레슨으로 돌아가", "레슨을 계속할 수 있습", "레슨처럼", "레슨입니다", "49–50레슨까지"):
            self.assertIn(s, ko, s)

    def test_ja_tek_kok(self):
        ja = read_all("ja")
        self.assertEqual(ja.count("授業"), 0)
        self.assertEqual(ja.count("講座"), 0)
        # Varlık denetimi (sayım tabanı DEĞİL): kök tümden kaybolmamalı.
        self.assertGreater(ja.count("レッスン"), 0, "ja.json'da レッスン kökü en az 1 kez geçmeli")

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


if __name__ == "__main__":
    unittest.main()
