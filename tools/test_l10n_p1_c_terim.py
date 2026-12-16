"""OST-103 P1 küme C: terim / anlam kaymaları (kaynağın söylediği değişmemeli).

Kimlik = en+tr kaynak çiftinin özeti (assets/l10n/<dil>.json anahtarı). Her satırda çeviri kaynağın terimini ya da
eylemini başka bir şeye çevirmişti: ar "gelir" (الدخل) yerine "giriş" (الإدخال) gerekir; ja 全音 "tam ses" demektir
("tüm notalar" değil); ja 一弦 "1. tel" demektir ("tek tel" değil); ja 紙に書いて kaynakta olmayan yeni bir yazma
adımı ekler; ko "Count in" düşmüştü; es-419/pl "yeniden çal" yerine "şarkıyla tekrarla" demişti; zh 局部配音 "dublaj"
demektir (voicing değil); de "nur wenig" koşulu ("burgu serbest hareket ediyorsa") miktara bağlıyordu; id "menyebut
alasannya" "adıyla reddeder" anlamını yitirmişti; ko "전에는" tarih sınırını dışlar ("Until" = 까지는).
Bekçi kimlik×dil başına: gereken kalıp VAR, kaynağı bozan eski kalıp YOK. Anlam incelemesi yapay zeka çapraz
doğrulamasıdır (ost-103/capraz-*.md); anadil incelemesi YAPILMADI (UNRUN).
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

# (dil, kimlik, gereken kalıp, yasak eski kalıp)
CASES = [
    ("ar", "c1db55dccfd4e996", "مستوى الإدخال", "مستوى الدخل"),
    ("ja", "401690afb0395770", "三度だけが変わるのに、すべての音を動かしています", "全音を動かしています"),
    ("ja", "96717d21ef2d504a", "ギターの弦1本", "ギターの一弦"),
    ("ja", "711ac33a112bddb2", "六つの音のうち、書かれた音名を四つ選び", "紙に書いて"),
    ("ko", "889f64f7ccf9f9c2", "예비박을 세고 실수해도 박을 유지하며", "연주하세요. 실수해도 박을 유지하며"),
    ("es-419", "d8c2f22a619b07e1", "Canta tu frase corta y vuelve a tocarla", "repítela cantando"),
    ("pl", "d8c2f22a619b07e1", "Zaśpiewaj krótką frazę i zagraj ją ponownie", "powtórz ją głosem"),
    ("zh-Hans", "ffba269f7ccc51ba", "更简单的局部和弦指法", "局部配音"),
    ("de", "fe38e4c4c4893adc", "korrigiere nur dann ein wenig, wenn sich der Wirbel frei bewegen lässt",
     "korrigiere nur wenig, wenn"),
    ("id", "a9ed087491bcca84", "menolak akor lain berdasarkan namanya", "dengan menyebut alasannya"),
    ("ko", "a9ed087491bcca84", "2026-08-04까지는", "2026-08-04 전에는"),
    # aynı kaynak cümlenin kardeş anahtarları
    ("ja", "9c57a0973736795d", "三度だけが変わるのに、すべての音を動かしています", "全音を動かしています"),
    ("ja", "e5fc83f8deeed8ae", "六つの音のうち、書かれた音名を四つ選び", "紙に書いて"),
    ("zh-Hans", "26cc2a6e2e5a3743", "更简单的局部和弦指法", "局部配音"),
    ("zh-Hans", "455383604e71426a", "更简单的局部和弦指法", "局部配音"),
    ("de", "1a76519694043f9e", "korrigiere nur dann ein wenig, wenn sich der Wirbel frei bewegen lässt",
     "korrigiere nur wenig, wenn"),
    ("de", "c7f5c382f84e0d12", "korrigiere nur dann ein wenig, wenn sich der Wirbel frei bewegen lässt",
     "korrigiere nur wenig, wenn"),
    ("ko", "0f674cd94797c041", "2026-08-04까지는", "2026-08-04 전에는"),
    ("ko", "6b1b2aa47b119ab1", "2026-08-04까지는", "2026-08-04 전에는"),
]


def _load(tag):
    return json.loads((L10N / f"{tag}.json").read_text(encoding="utf-8"))["messages"]


class TerimAnlam(unittest.TestCase):
    def test_kimlikler_katalogda(self):
        for tag, mid, _must, _old in CASES:
            self.assertIn(mid, _load(tag), f"{tag}: {mid} katalogda yok")

    def test_terim_kaynaga_sadik(self):
        for tag, mid, must, old in CASES:
            text = _load(tag)[mid]
            self.assertIn(must, text, f"{tag}/{mid}: kaynağa sadık terim/eylem yok")
            self.assertNotIn(old, text, f"{tag}/{mid}: kaynağı bozan eski kalıp duruyor")


if __name__ == "__main__":
    unittest.main()
