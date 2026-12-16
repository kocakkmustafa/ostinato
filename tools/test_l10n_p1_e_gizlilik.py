"""OST-103 P1 küme E: gizlilik / kamera taahhüdünün gücü (video telefondan/cihazdan ASLA çıkmaz).

Kaynak (en/tr): "Video never leaves your phone." / "Video telefonundan çıkmaz." ve ham video için
"never leaves this device either way". Çeviri bu taahhüdü daha dar bir eyleme ("gönderilmez") indirgememeli.
P1-A aynı hatayı 3cc766b33b105c1f'te düzeltti; kardeş anahtar 4600d2d324110e44 ja'da kaçmıştı.
Bekçi: (dil, kimlik) -> gereken kalıp VAR, zayıflatan eski kalıp YOK. Anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"


def _load(lang):
    return json.loads((L10N / f"{lang}.json").read_text(encoding="utf-8"))["messages"]


# (dil, kimlik) -> gereken kalıp
GEREKEN = {
    ("ja", "4600d2d324110e44"): "スマートフォンの外に出ることはありません",
}
# (dil, kimlik) -> o değerde bulunmaması gereken zayıflatıcı kalıp
YASAK = {
    ("ja", "4600d2d324110e44"): "送信されません",
}


def _text(value):
    return value if isinstance(value, str) else " ".join(value.values())


class GizlilikTaahhudu(unittest.TestCase):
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
