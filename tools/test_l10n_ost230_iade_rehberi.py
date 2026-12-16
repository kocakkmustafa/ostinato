"""OST-230: üyelik sayfası için mağaza iadesi rehberi metni (14 dil) bekçisi.

İki çift (en+tr = kaynak; kimlik = sha256(en + NUL + tr)[:16]): refundGuide (bilgi) ve refundLink (bağlantı etiketi).
Bekçi: (1) çift lib/app/membership_copy.dart'ta ve content/ui/membership.json aynasında var; (2) kimlik
lib/app/app_message_ids.dart haritasında; (3) 14 katalogun her birinde kimlik için BEKLENEN metin birebir var;
(4) hiçbir dilde vaat/yasak sözcük yok, rehber metni iki mağaza adını (çevrilmeden) içerir.
Kod yalnız bilgi verir: iade sonucunu vaat etmez, fiyat/abonelik koşulunu değiştirmez. Anadil incelemesi YAPILMADI (UNRUN).
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "assets" / "l10n"

EN_GUIDE = ("Purchases are made through the App Store or Google Play, so refund requests are made in that store "
            "and the store decides the outcome. This note does not change the price or the terms of your plan.")
TR_GUIDE = ("Satın alma App Store ya da Google Play üzerinden yapıldığı için iade isteği de o mağazada yapılır; "
            "sonucu mağaza belirler. Bu not fiyatı ya da abonelik koşullarını değiştirmez.")
EN_LINK = "Request a refund in the store"
TR_LINK = "Mağazada iade iste"

# dil -> (refundGuide, refundLink)
TEXTS = {
    "en": (EN_GUIDE, EN_LINK),
    "tr": (TR_GUIDE, TR_LINK),
    "ar": ("تتم عمليات الشراء عبر App Store أو Google Play، لذا يُقدَّم طلب استرداد المبلغ في ذلك المتجر ويقرّر المتجر النتيجة. لا تغيّر هذه الملاحظة السعر ولا شروط اشتراكك.",
           "اطلب استرداد المبلغ من المتجر"),
    "de": ("Käufe laufen über den App Store oder Google Play. Eine Rückerstattung beantragst du deshalb in diesem Store, und der Store entscheidet über das Ergebnis. Dieser Hinweis ändert weder den Preis noch die Bedingungen deines Abos.",
           "Rückerstattung im Store anfragen"),
    "es-419": ("Las compras se hacen a través de App Store o Google Play, así que el reembolso se solicita en esa tienda y la tienda decide el resultado. Esta nota no cambia el precio ni las condiciones de tu suscripción.",
               "Solicitar reembolso en la tienda"),
    "fr": ("Les achats passent par l'App Store ou Google Play : une demande de remboursement se fait donc dans cette boutique, et c'est la boutique qui décide du résultat. Cette note ne modifie ni le prix ni les conditions de ton abonnement.",
           "Demander un remboursement dans la boutique"),
    "hi": ("खरीदारी App Store या Google Play के ज़रिए होती है, इसलिए रिफ़ंड का अनुरोध उसी स्टोर में किया जाता है और नतीजा स्टोर तय करता है। यह नोट कीमत या आपकी सदस्यता की शर्तें नहीं बदलता।",
           "स्टोर में रिफ़ंड माँगें"),
    "id": ("Pembelian dilakukan lewat App Store atau Google Play, jadi permintaan pengembalian dana diajukan di toko itu dan toko yang menentukan hasilnya. Catatan ini tidak mengubah harga atau ketentuan langgananmu.",
           "Minta pengembalian dana di toko"),
    "it": ("Gli acquisti passano dall'App Store o da Google Play, quindi la richiesta di rimborso si fa in quello store e a decidere l'esito è lo store. Questa nota non cambia il prezzo né le condizioni del tuo abbonamento.",
           "Richiedi un rimborso nello store"),
    "ja": ("購入はApp StoreまたはGoogle Play経由で行われるため、返金の依頼もそのストアで行い、結果はストアが判断します。このお知らせは、料金やサブスクリプションの条件を変更するものではありません。",
           "ストアで返金を依頼"),
    "ko": ("구매는 App Store 또는 Google Play를 통해 이루어지므로 환불 요청도 해당 스토어에서 하며 결과는 스토어가 결정합니다. 이 안내는 가격이나 구독 조건을 바꾸지 않습니다.",
           "스토어에서 환불 요청"),
    "pl": ("Zakupy odbywają się przez App Store lub Google Play, więc o zwrot pieniędzy prosisz w tym sklepie, a o wyniku decyduje sklep. Ta uwaga nie zmienia ceny ani warunków Twojej subskrypcji.",
           "Poproś o zwrot w sklepie"),
    "pt-BR": ("As compras são feitas pela App Store ou pelo Google Play, então o pedido de reembolso é feito nessa loja, e quem decide o resultado é a loja. Esta nota não altera o preço nem as condições da sua assinatura.",
              "Pedir reembolso na loja"),
    "zh-Hans": ("购买通过 App Store 或 Google Play 完成，因此退款申请也在该商店提出，结果由商店决定。本说明不会改变价格或你的订阅条款。",
                "在商店申请退款"),
}

# en/tr kaynağında bulunmaması gereken vaat sözcükleri (K-81/H-26: yeni vaat yok)
YASAK_EN = re.compile(r"\b(guarantee\w*|always|never|yet|soon|expert\w*|coming)\b", re.IGNORECASE)
YASAK_TR = re.compile(r"garanti|kesin|her zaman|asla|henüz|yakında|uzman", re.IGNORECASE)


def mid(en, tr):
    return hashlib.sha256(f"{en}\0{tr}".encode("utf-8")).hexdigest()[:16]


GUIDE_ID = mid(EN_GUIDE, TR_GUIDE)
LINK_ID = mid(EN_LINK, TR_LINK)


class IadeRehberi(unittest.TestCase):
    def test_14_dil(self):
        tags = sorted(p.stem for p in L10N.glob("*.json") if "." not in p.stem)
        self.assertEqual(sorted(TEXTS), tags)

    def test_dart_kaynagi(self):
        src = (ROOT / "lib" / "app" / "membership_copy.dart").read_text(encoding="utf-8")
        for s in (EN_GUIDE, TR_GUIDE, EN_LINK, TR_LINK):
            self.assertIn(s, src, f"membership_copy.dart'ta yok: {s[:40]}")

    def test_json_aynasi(self):
        mirror = json.loads((ROOT / "content" / "ui" / "membership.json").read_text(encoding="utf-8"))
        pairs = {(m["en"], m["tr"]) for m in mirror["messages"]}
        self.assertIn((EN_GUIDE, TR_GUIDE), pairs)
        self.assertIn((EN_LINK, TR_LINK), pairs)

    def test_kimlik_haritada(self):
        table = (ROOT / "lib" / "app" / "app_message_ids.dart").read_text(encoding="utf-8")
        self.assertIn(f'"{GUIDE_ID}"', table)
        self.assertIn(f'"{LINK_ID}"', table)

    def test_katalog_metinleri(self):
        for tag, (guide, link) in TEXTS.items():
            msgs = json.loads((L10N / f"{tag}.json").read_text(encoding="utf-8"))["messages"]
            self.assertEqual(msgs.get(GUIDE_ID), guide, f"{tag}: refundGuide")
            self.assertEqual(msgs.get(LINK_ID), link, f"{tag}: refundLink")

    def test_magaza_adlari_cevrilmez(self):
        for tag, (guide, _link) in TEXTS.items():
            self.assertIn("App Store", guide, tag)
            self.assertIn("Google Play", guide, tag)

    def test_vaat_yok(self):
        for s in (EN_GUIDE, EN_LINK):
            self.assertIsNone(YASAK_EN.search(s), s)
        for s in (TR_GUIDE, TR_LINK):
            self.assertIsNone(YASAK_TR.search(s), s)
        for tag, (guide, link) in TEXTS.items():
            for s in (guide, link):
                self.assertNotRegex(s, r"\{v\d+\}", f"{tag}: yer tutucu yok")
                self.assertNotRegex(s, r"\d", f"{tag}: sayı/oran yok")


if __name__ == "__main__":
    unittest.main()
