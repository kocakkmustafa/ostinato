"""OST-103 P2-A: nota-süre kartlarında "Rest(1)" belirteci her dilde yerelleşmiş ve kendi içinde tutarlı.

Dört mesaj (e59cbd5f plan kartı; d7d19559, 8f444df2, c33445c7 okuma kartı ailesi) susu "Rest(1)" ile yazar.
tr/es-419/pt-BR/de/fr/ar/ja yerelleşmiş; it ve ko e59cbd5f'de yerelleşmiş ama diğer üçünde "Rest(1)" kalmış;
pl/hi/id/zh-Hans dördünde de "Rest(1)". Bu bekçi: en dışında hiçbir katalogda "Rest(" yok; her dilde belirteç
dilin kendi sözcüğüdür, dört mesajda aynıdır ve sayısı en'deki "Rest(1)" sayısına eşittir; kart satırları (1 | ... 4 | ...)
en ile eşit sayıdadır. Mesaj kimlikleri ve sayısal içerik değişmez. Anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

KIMLIKLER = (
    "e59cbd5fe6f510a0",
    "d7d19559d6d337ed",
    "8f444df23cec24d5",
    "c33445c7a99e8903",
)
# dil -> "(1)" öncesi sus belirteci (dilin kendi düzyazısındaki sözcük)
BELIRTEC = {
    "tr": "Sus",
    "es-419": "Silencio",
    "pt-BR": "Pausa",
    "de": "Pause",
    "fr": "Silence",
    "ar": "سكتة",
    "ja": "休符",
    "it": "Pausa",
    "ko": "쉼",
    "pl": "Pauza",
    "hi": "विराम",
    "id": "Istirahat",
    "zh-Hans": "休止",
}
KART_SATIRI = re.compile(r"(?m)^[1-4] \| ")


def _load(lang):
    return json.loads((L10N / f"{lang}.json").read_text(encoding="utf-8"))["messages"]


def _text(value):
    return value if isinstance(value, str) else " ".join(value.values())


class RestBelirteci(unittest.TestCase):
    def test_en_kaynak_sayilari(self):
        en = _load("en")
        for mid in KIMLIKLER:
            with self.subTest(id=mid):
                self.assertGreaterEqual(_text(en[mid]).count("Rest(1)"), 3)

    def test_en_disinda_rest_yok(self):
        for lang in BELIRTEC:
            msgs = _load(lang)
            for mid in KIMLIKLER:
                with self.subTest(lang=lang, id=mid):
                    self.assertNotIn("Rest(", _text(msgs[mid]))

    def test_belirtec_dilin_sozcugu_ve_sayi_en_ile_esit(self):
        en = _load("en")
        for lang, tok in BELIRTEC.items():
            msgs = _load(lang)
            for mid in KIMLIKLER:
                with self.subTest(lang=lang, id=mid):
                    beklenen = _text(en[mid]).count("Rest(1)")
                    self.assertEqual(_text(msgs[mid]).count(f"{tok}(1)"), beklenen)

    def test_kart_satirlari_en_ile_esit(self):
        en = _load("en")
        for lang in BELIRTEC:
            msgs = _load(lang)
            for mid in KIMLIKLER:
                with self.subTest(lang=lang, id=mid):
                    self.assertEqual(
                        len(KART_SATIRI.findall(_text(msgs[mid]))),
                        len(KART_SATIRI.findall(_text(en[mid]))),
                    )


if __name__ == "__main__":
    unittest.main()
