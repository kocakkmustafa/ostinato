"""OST-103 P1 küme D: ko kataloğunda ek (조사) yazım hataları.

Çapraz doğrulama (ost-103/capraz-*.md) iki yazım hatası buldu: "음계을" (음계 = ünlüyle biter → 를) ve
"단화음를" (단화음 = ünsüzle biter → 을). Anlam değişmez; yalnız yazım. Bekçi: bilinen iki hatalı kalıp
ko.json'da HİÇBİR değerde geçmemeli, ilgili kimliklerde doğru kalıp VAR olmalı. Anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KO = json.loads((ROOT / "assets" / "l10n" / "ko.json").read_text(encoding="utf-8"))["messages"]

# kimlik -> gereken kalıp
CASES = {
    "1fb75d74717bd93c": "A 마이너 펜타토닉 음계를 골라",
    "75b70a194151bf0b": "A 마이너 펜타토닉 음계를 골라",
    "cbae43400f7f0d7a": "A 마이너 펜타토닉 음계를 골라",
    "88701a1f08ae0745": "장화음·단화음을 고를",
}
# katalogda hiçbir değerde bulunmaması gereken hatalı kalıplar
YASAK = ("음계을", "단화음를")


def _values():
    for mid, v in KO.items():
        yield mid, (list(v.values()) if isinstance(v, dict) else [v])


class KoYazim(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for mid in CASES:
            self.assertIn(mid, KO, f"{mid} ko kataloğunda yok")

    def test_dogru_kalip_var(self):
        for mid, needle in CASES.items():
            text = KO[mid] if isinstance(KO[mid], str) else " ".join(KO[mid].values())
            self.assertIn(needle, text, f"{mid}: doğru ek yok")

    def test_hatali_kalip_yok(self):
        for mid, texts in _values():
            for text in texts:
                for bad in YASAK:
                    self.assertNotIn(bad, text, f"{mid}: hatalı ek '{bad}'")


if __name__ == "__main__":
    unittest.main()
