"""OST-103 P1 küme H: kaynakta OLMAYAN "henüz / yet" eklemesi (gelecek vaadi ima eden durum etiketleri).

Kaynak (en) yalın: "not met", "Not passed this run", "below the target", "No measured lessons in this build.",
"No tuning measured.", "Progress unknown". Çeviriler "noch nicht / ainda / belum / 아직 …" ekleyip "ileride olacak"
izlenimi veriyordu (P1-B ile aynı sınıf; ayrı gözden geçiren 15 kimlik × 13 dil okudu: ost-103/gozden-gecirme-P1H.md).
Bekçi: onaylı hücrelerde (dil, kimlik) metin TAM olarak onaylı değerdir ve "henüz" soyu sözcük YOKTUR.
Koşullu yönergelerde ("belum lulus", "noch nicht bestanden" koşul cümlesi) doğal kullanım SADIK sayıldı; kapsam dışı.
Anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"


def _load(lang):
    # YENİ-13: lesson text lives in assets/l10n/<lang>.<course>.json next to the main catalog.
    out = {}
    for p in [L10N / f"{lang}.json", *sorted(L10N.glob(f"{lang}.*.json"))]:
        out.update(json.loads(p.read_text(encoding="utf-8"))["messages"])
    return out


def _text(value):
    return value if isinstance(value, str) else " ".join(value.values())


# (dil, kimlik) -> (onaylı TAM değer, değerde bulunmaması gereken "henüz" soyu kalıp)
HUCRE = {
    ("pt-BR", "bda34aee58dc3145"): ("não atingido", "ainda"),
    ("de", "bda34aee58dc3145"): ("nicht erreicht", "noch nicht"),
    ("ar", "bda34aee58dc3145"): ("لم يتحقق", "بعد"),
    ("it", "bda34aee58dc3145"): ("non raggiunta", "ancora"),
    ("ko", "bda34aee58dc3145"): ("충족하지 못함", "아직"),
    ("id", "bda34aee58dc3145"): ("tidak tercapai", "belum"),
    ("pl", "bda34aee58dc3145"): ("nieosiągnięty", "jeszcze"),
    ("hi", "bda34aee58dc3145"): ("पूरा नहीं हुआ", "अभी"),
    ("de", "d678e530bf89d88c"): ("In diesem Durchgang nicht bestanden", "noch nicht"),
    ("fr", "d678e530bf89d88c"): ("Non réussie lors de ce passage", "encore"),
    ("ko", "d678e530bf89d88c"): ("이번 연주에서는 통과하지 못함", "아직"),
    ("id", "d678e530bf89d88c"): ("Tidak lulus pada permainan ini", "belum"),
    ("fr", "d32f76eeb1be0175"): ("Changements comptés : en dessous de l'objectif.", "encore"),
    ("ko", "d32f76eeb1be0175"): ("집계된 전환: 목표에 못 미침.", "아직"),
    ("id", "9ba7734a0f9ad351"): ("Tidak ada pelajaran terukur di versi ini.", "belum"),
    ("id", "be1d053e0ce0053e"): ("Tidak ada penyetelan yang diukur.", "belum"),
    ("id", "1af3698a12f86c73"): ("Kemajuan tidak diketahui", "belum"),
    ("id", "d88218466d848e1e"): (
        "Pelajaran terkunci sengaja tetap terlihat. Alasannya terkunci adalah nama pengukuran yang tidak kami miliki, "
        "bukan ambang yang gagal kamu capai.",
        "belum",
    ),
    ("ar", "9a448ff4fce4e3de"): (
        "إن لم يُجتز جزء السلم، فاصعد سلّم السرعة مجدداً حتى ♩=90، ثم أعد ذلك الجزء وحده.",
        "بعد",
    ),
}


class YetEkleme(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for lang, mid in sorted(HUCRE):
            with self.subTest(lang=lang, id=mid):
                self.assertIn(mid, _load(lang), f"{lang}: {mid} katalogda yok")

    def test_onayli_deger(self):
        for (lang, mid), (deger, _) in sorted(HUCRE.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertEqual(_text(_load(lang)[mid]), deger, f"{lang}/{mid}: onaylı değer değil")

    def test_henuz_soyu_yok(self):
        for (lang, mid), (_, bad) in sorted(HUCRE.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertNotIn(bad.lower(), _text(_load(lang)[mid]).lower(), f"{lang}/{mid}: kaynakta olmayan '{bad}'")


if __name__ == "__main__":
    unittest.main()
