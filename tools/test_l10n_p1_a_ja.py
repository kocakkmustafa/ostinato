"""OST-103 P1 küme A: ja kataloğunda "only after / never" (kaynağın kesin sınırı) düşmemeli.

Kimlik = en+tr kaynak çiftinin özeti (assets/l10n/<dil>.json anahtarı). Kaynaklar (en, tr) bu sınırı
açıkça söyler: "only after …" / "yalnız …" ve "never …". Japoncada "てから" yalnız sırayı bildirir,
"に限り / にのみ" sınırı koyar; "送信されません" yalnız gönderimi, "外に出ることはありません" cihazdan çıkışı anlatır.
Bekçi kimlik×dil başına: gereken kalıp VAR, kaynağı zayıflatan eski kalıp YOK. Anlam incelemesi yapay zeka
çapraz doğrulamasıdır (ost-103/capraz-*.md); anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JA = json.loads((ROOT / "assets" / "l10n" / "ja.json").read_text(encoding="utf-8"))["messages"]

# kimlik -> (gereken kalıplar, yasak eski kalıplar, gerekçe)
CASES = {
    "43b2e86fe5c7079c": (
        ["楽にできるようになってからに限り、G（3-5-5-4-3-3）"],
        ["楽にできてからG"],
        "en/tr: 'only after staged barre contact is comfortable' — sınır düşmüş",
    ),
    "377578068104e991": (
        ["楽にできるようになってからに限り、G（3-5-5-4-3-3）"],
        ["楽にできてからG"],
        "43b2e86fe5c7079c ile aynı cümle: 'only after staged barre contact is comfortable'",
    ),
    "455383604e71426a": (
        ["楽にできるようになってからに限り、G（3-5-5-4-3-3）"],
        ["楽にできてからG"],
        "43b2e86fe5c7079c ile aynı cümle (çok satırlı anahtar)",
    ),
    "776e8ade6cf7be9c": (
        ["楽にできるようになってからに限り、F 1-3-3-2-1-1"],
        ["楽にできてから、F"],
        "en/tr: 'Only after partial contact is comfortable' — sınır düşmüş",
    ),
    "c852228b0e6f4c58": (
        ["楽にできるようになってからに限り、F 1-3-3-2-1-1"],
        ["楽にできてから、F"],
        "776e8ade6cf7be9c ile aynı cümle",
    ),
    "955f1e1979b02aab": (
        ["楽に繰り返せた後にのみ速めましょう"],
        ["楽に繰り返せてから速めます"],
        "en/tr: 'Increase only after a comfortable repeat' — 'only' düşmüş",
    ),
    "3cc766b33b105c1f": (
        ["動画がスマートフォンの外に出ることはありません"],
        ["送信されません"],
        "en: 'Video never leaves your phone' — 'gönderilmez' yalnız gönderimi söyler",
    ),
    "7e70443302ae36e6": (
        ["録音として保存したり送信したりすることは決してありません"],
        ["保存したり送信したりしません"],
        "en: 'never recorded or uploaded' — 'never' düşmüş",
    ),
    "c9b94151daf49450": (
        ["保存されることは決してありません", "端末から出ることも決してありません"],
        ["保存せず、端末からも送信しません"],
        "en: 'never stored … never leaves this device' — 'never' düşmüş, 'leaves' → 'gönderim'e daralmış",
    ),
    "6071059b27b40eae": (
        ["録音も送信も決してされません"],
        ["録音も送信もされません"],
        "en: 'never recorded or uploaded' — 'never' düşmüş",
    ),
}


class JaOnlyAfterNever(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for mid in CASES:
            self.assertIn(mid, JA, f"{mid} ja kataloğunda yok")

    def test_kesin_sinir_korunur(self):
        for mid, (must, must_not, why) in CASES.items():
            text = JA[mid]
            for needle in must:
                self.assertIn(needle, text, f"{mid}: gereken kalıp yok ({why})")
            for needle in must_not:
                self.assertNotIn(needle, text, f"{mid}: zayıflatan eski kalıp duruyor ({why})")


if __name__ == "__main__":
    unittest.main()
