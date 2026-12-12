"""OST-077 PR-2: üyelik sayfası "…tarihine kadar geçerli" metni (validUntil, 14 dil) bekçisi.

Tek çift (en+tr = kaynak; kimlik = sha256(en + NUL + tr)[:16]): validUntil, tek yer tutucu {v0} (yalnız TARİH).
Bekçi: (1) çift lib/app/membership_copy.dart'ta ve content/ui/membership.json aynasında var; (2) kimlik
lib/app/app_message_ids.dart tablosunda ve yer tutucu haritasında ({"v0": 1}); (3) 14 katalogun her birinde
kimlik için BEKLENEN metin birebir var ve tam bir {v0} içeriyor; (4) hiçbir dilde "yenilenir/otomatik/renew"
türü bir yenileme sözü yok (sunucuda otomatik yenileme bilgisi yok: yalnız "…kadar geçerli" denir; H-52 md.4).
Anadil incelemesi YAPILMADI (UNRUN): çeviriler Yönetim/İçerik incelemesine bırakılır (OST-261 listesi).
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

EN = "Your membership is valid until {v0}."
TR = "Üyeliğin {v0} tarihine kadar geçerli."

# dil -> metin
TEXTS = {
    "en": EN,
    "tr": TR,
    "ar": "عضويتك سارية حتى {v0}.",
    "de": "Deine Mitgliedschaft gilt bis {v0}.",
    "es-419": "Tu membresía es válida hasta el {v0}.",
    "fr": "Ton abonnement est valable jusqu’au {v0}.",
    "hi": "आपकी सदस्यता {v0} तक मान्य है।",
    "id": "Keanggotaanmu berlaku hingga {v0}.",
    "it": "L’abbonamento è valido fino al {v0}.",
    "ja": "メンバーシップは{v0}まで有効です。",
    "ko": "멤버십은 {v0}까지 유효합니다.",
    "pl": "Twoje członkostwo jest ważne do {v0}.",
    "pt-BR": "Sua assinatura é válida até {v0}.",
    "zh-Hans": "你的会员资格有效期至{v0}。",
}

# Yenileme/otomatik söz: hiçbir dilde olmamalı (kök sözcükler).
FORBIDDEN = re.compile(
    r"renew|auto|yenile|otomatik|erneuer|automat|renouvel|renov|rinnov|perpanjang|更新|갱신|odnow|gewöhn"
    r"|नवीनीकर|تجديد|تلقائي|续订|自动|自動",
    re.IGNORECASE,
)


def message_id(en: str, tr: str) -> str:
    return hashlib.sha256(f"{en}\0{tr}".encode("utf-8")).hexdigest()[:16]


VALID_ID = message_id(EN, TR)


class ValidUntilL10n(unittest.TestCase):
    def test_source_pair_in_copy_and_mirror(self):
        copy = (ROOT / "lib/app/membership_copy.dart").read_text("utf-8")
        self.assertIn("static const UiCopy validUntil", copy)
        self.assertIn(EN, copy)
        self.assertIn(TR, copy)
        mirror = json.loads((ROOT / "content/ui/membership.json").read_text("utf-8"))
        rows = {m["id"]: m for m in mirror["messages"]}
        self.assertEqual((rows["validUntil"]["en"], rows["validUntil"]["tr"]), (EN, TR))

    def test_id_in_table_and_placeholder_map(self):
        table = (ROOT / "lib/app/app_message_ids.dart").read_text("utf-8")
        self.assertIn(f'"{VALID_ID}",', table)
        self.assertIn(f'"{VALID_ID}": {{"v0": 1}},', table)

    def test_every_catalog_has_the_exact_text_with_one_placeholder(self):
        self.assertEqual(set(TEXTS), {p.stem for p in L10N.glob("*.json") if "." not in p.stem})
        for tag, expected in TEXTS.items():
            msgs = json.loads((L10N / f"{tag}.json").read_text("utf-8"))["messages"]
            self.assertEqual(msgs.get(VALID_ID), expected, f"{tag}: validUntil")
            self.assertEqual(expected.count("{v0}"), 1, tag)
            self.assertEqual(re.findall(r"\{[^}]*\}", expected), ["{v0}"], tag)

    def test_no_renewal_claim_in_any_language(self):
        for tag, text in TEXTS.items():
            self.assertIsNone(FORBIDDEN.search(text), f"{tag}: yenileme sözü")


if __name__ == "__main__":
    unittest.main()
