"""OST-103 P1 küme F: "yalnız denemeden SONRA çalınır" kısıtının gücü (ja d505cc1bf7d4636f).

Kaynak (en): "the line itself plays only after your try, for comparison". Çeviri "yalnız" kısıtını taşımalı;
"試したあとに" yalnızca "denemeden sonra" der ve "önce çalmaz" güvencesini düşürür. Aynı ailenin öteki 5 kimliği
(P1-A) "あとで初めて" kullanıyor. Ayrı gözden geçiren 66 hücreyi okudu: tek ZAYIF bu (ost-103/gozden-gecirme-P1F.md).
Bekçi: (dil, kimlik) -> gereken kalıp VAR, zayıflatan eski kalıp YOK. Anadil incelemesi YAPILMADI (UNRUN).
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


GEREKEN = {
    ("ja", "d505cc1bf7d4636f"): "あなたが試したあとで初めて",
}
YASAK = {
    ("ja", "d505cc1bf7d4636f"): "試したあとに",
}


class YalnizSonra(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for lang, mid in sorted(set(GEREKEN) | set(YASAK)):
            with self.subTest(lang=lang, id=mid):
                self.assertIn(mid, _load(lang), f"{lang}: {mid} katalogda yok")

    def test_gereken_kalip_var(self):
        for (lang, mid), needle in sorted(GEREKEN.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertIn(needle, _text(_load(lang)[mid]), f"{lang}/{mid}: gereken kalıp yok")

    def test_zayiflatan_kalip_yok(self):
        for (lang, mid), bad in sorted(YASAK.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertNotIn(bad, _text(_load(lang)[mid]), f"{lang}/{mid}: zayıflatan kalıp '{bad}'")


if __name__ == "__main__":
    unittest.main()
