"""OST-103 P1 küme G: ja ve zh-Hans terim hataları (kaynak en ile eşleştirildi; ayrı gözden geçiren ONAY).

ja: "全音" (tam ton aralığı) kaynaktaki "every melody note" yerine; "全音階" (diatonik) kaynaktaki "complete scale"
yerine; "一弦" ("1. tel") kaynaktaki genel "one string" yerine (a87d4e25 aynı cümlede "1弦" ile karışır).
zh-Hans: "配音" (dublaj/seslendirme) kaynaktaki akor "voicing" yerine → "按法" (katalogda aynı kavram zaten "按法").
Meşru "全音" (tam ton) ve "一弦ずつ/一弦分" kalıpları bu bekçinin KAPSAMI DIŞINDADIR. Anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"


def _load(lang):
    return json.loads((L10N / f"{lang}.json").read_text(encoding="utf-8"))["messages"]


def _text(value):
    return value if isinstance(value, str) else " ".join(value.values())


# (dil, kimlik) -> gereken kalıp
GEREKEN = {
    ("ja", "8142fb6924e20d63"): "旋律のすべての音を覆っています",
    ("ja", "a58388f11848dd03"): "旋律のすべての音を覆っています",
    ("ja", "2a4772580297fb9f"): "音階全体を弾き直す前に",
    ("ja", "318685d29d560430"): "音階全体を弾き直す前に",
    ("ja", "a87d4e25ae096884"): "1本の弦を軽く弾きましょう",
    ("ja", "b6d5044cdf15464d"): "1本の弦をそれ専用のペグまで",
    ("ja", "103975ee48108de7"): "1本の弦だけを狙う操作",
    ("ja", "3029f1d7f9d98e9f"): "変化する1本の弦だけで",
    ("zh-Hans", "6ba2f75bc59c55ba"): "更小、更舒适的按法",
    ("zh-Hans", "aff201a13c67e1d7"): "两种按法",
    ("zh-Hans", "e66527e0d417647a"): "三音按法",
}
# (dil, kimlik) -> o değerde bulunmaması gereken eski kalıp
YASAK = {
    ("ja", "8142fb6924e20d63"): "旋律の全音",
    ("ja", "a58388f11848dd03"): "旋律の全音",
    ("ja", "2a4772580297fb9f"): "全音階",
    ("ja", "318685d29d560430"): "全音階",
    ("ja", "a87d4e25ae096884"): "一弦を軽く",
    ("ja", "b6d5044cdf15464d"): "一弦をそのペグ",
    ("ja", "103975ee48108de7"): "一弦だけ",
    ("ja", "3029f1d7f9d98e9f"): "一弦だけ",
    ("zh-Hans", "6ba2f75bc59c55ba"): "配音",
    ("zh-Hans", "aff201a13c67e1d7"): "配音",
    ("zh-Hans", "e66527e0d417647a"): "配音",
}


class TerimJaZh(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for lang, mid in sorted(set(GEREKEN) | set(YASAK)):
            with self.subTest(lang=lang, id=mid):
                self.assertIn(mid, _load(lang), f"{lang}: {mid} katalogda yok")

    def test_gereken_kalip_var(self):
        for (lang, mid), needle in sorted(GEREKEN.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertIn(needle, _text(_load(lang)[mid]), f"{lang}/{mid}: gereken kalıp yok")

    def test_eski_kalip_yok(self):
        for (lang, mid), bad in sorted(YASAK.items()):
            with self.subTest(lang=lang, id=mid):
                self.assertNotIn(bad, _text(_load(lang)[mid]), f"{lang}/{mid}: eski kalıp '{bad}'")

    def test_zh_pei_yin_hicbir_degerde_yok(self):
        kotu = [mid for mid, v in _load("zh-Hans").items() if "配音" in _text(v)]
        self.assertEqual(kotu, [], "zh-Hans: 'voicing' için '配音' (dublaj) geçen kimlikler")


if __name__ == "__main__":
    unittest.main()
