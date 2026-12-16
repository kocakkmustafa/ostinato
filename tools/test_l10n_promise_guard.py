"""l10n vaat taraması (kural A2) öz-testi: onaysız eşleşme KIRMIZI, onaylı YEŞİL."""
import unittest

import validate_surface_honesty as gate

# Gerçek katalog biçimi: {dil: {hash: metin}}. de "bald", es "pronto" gibi
# kelimeler dil desenlerinin eşleştirdiği ham vaat sözcükleridir.
CATALOGS = {
    "en": {"k1": "Coming soon"},
    "tr": {"k1": "Yakında"},
    "de": {"k1": "Bald verfügbar", "k2": "Gitarre stimmen"},
    "es-419": {"k1": "Próximamente", "k2": "Afina la guitarra"},
}
OK = {"etiket": "kisit", "gerekce": "test"}


class L10nPromiseGuard(unittest.TestCase):
    def test_en_tr_kapsam_disi(self):
        hits = gate.l10n_promise_hits({"en": {"a": "coming soon"}, "tr": {"a": "yakında"}})
        self.assertEqual(hits, {})

    def test_onaysiz_eslesme_kirmizi(self):
        v = gate.l10n_promise_violations(CATALOGS, {})
        self.assertEqual(len(v), 1)
        self.assertIn("k1", v[0])
        self.assertIn("onaylı listede yok", v[0])

    def test_onayli_yesil(self):
        self.assertEqual(gate.l10n_promise_violations(CATALOGS, {"k1": OK}), [])

    def test_eslesmeyen_anahtar_onaysiz_sorun_degil(self):
        self.assertEqual(gate.l10n_promise_hits(CATALOGS).keys(), {"k1"})

    def test_olu_hash_kirmizi(self):
        v = gate.l10n_promise_violations(CATALOGS, {"k1": OK, "k2": OK})
        self.assertEqual(len(v), 1)
        self.assertIn("ölü hash", v[0])

    def test_gecersiz_etiket_veya_bos_gerekce_kirmizi(self):
        for entry in ({"etiket": "vaat", "gerekce": "x"}, {"etiket": "ders", "gerekce": ""}):
            v = gate.l10n_promise_violations(CATALOGS, {"k1": entry})
            self.assertEqual(len(v), 1)

    def test_degisen_metin_yeni_vaat_ise_hash_degisir_onay_gecmez(self):
        # Kaynak metin değişince hash değişir; eski onay yeni hash'i kapsamaz.
        moved = {"de": {"k9": "Bald verfügbar"}}
        v = gate.l10n_promise_violations(moved, {"k1": OK})
        self.assertEqual(len(v), 2)  # k9 onaysız + k1 ölü

    def test_gercek_depo_yesil(self):
        catalogs = gate.load_l10n_catalogs()
        self.assertEqual(len([k for k in catalogs if '.' not in k]), 14)  # + YENİ-13 kurs dosyaları
        self.assertEqual(
            gate.l10n_promise_violations(catalogs, gate.L10N_PROMISE_APPROVED), [])


def _foreign_hit(text):
    return gate.l10n_promise_hits({"xx": {"k": text}}) != {}


class YetEquivalentsTightened(unittest.TestCase):
    """OST-214: "yet/henüz" anlamlı kalıplar 14 dilde yakalanır; sıkılaşma
    yalnız yönde (eski örnekler öz-testte durur), "şimdi" anlamlı sözcük susar."""

    MUST_CATCH = (
        # it: "ancora" (non può ancora / ancora non)
        "Il motore non può ancora misurare una lezione",
        "Ancora non disponibile",
        # pl: "jeszcze" (nie potrafi jeszcze / jeszcze nie)
        "Silnik nie potrafi jeszcze zmierzyć lekcji",
        "Część, której jeszcze nie zaliczyłeś",
        # ar: cümle sonu "بعد" (henüz)
        "لا يستطيع المحرك قياس الدرس بعد",
        "الجزء الذي لم تجتزه بعد.",
        # hi: "अभी" + olumsuzluk (henüz anlamlı)
        "इंजन अभी माप नहीं सकता",
        "सिर्फ वही दोहराएँ जो अभी पास नहीं हुआ",
        "अभी तक उपलब्ध नहीं",
        # hi: kısa olumsuzluk "न"/"मत" ve virgülle bölünen olumsuzluk (gözden geçiren bulgusu)
        "अभी सुर में न आए तार",
        "अभी C न बजाएँ",
        "अभी C मत बजाएँ",
        "अभी केवल सिम्युलेटेड डेटा, असली फ़ोन पर नहीं",
        "अभी बाकी है",
        # es / pt / de: olumsuzluk + todavía/aún/ainda, noch kein
        "El motor no puede medir una lección todavía.",
        "O motor não consegue medir uma lição ainda.",
        "Es gibt noch keinen Test",
    )
    MUST_STAY_GREEN = (
        # hi "अभी" = şimdi (henüz DEĞİL)
        "कान की ट्रेनिंग अभी उपलब्ध हैं",
        "आप अभी शुरू कर सकते हैं",
        # ar "بعد" = sonra (cümle sonu değil)
        "بعد الدرس تحقق من النتيجة",
        "دع اليد تنتقل أبعد؛ وتحديد كل وتر مستبعد،",
        # it/pl/es/pt: "hâlâ / daha" anlamı (henüz DEĞİL)
        "non su uno che stai ancora imparando",
        "Zagraj jeszcze raz, nie spiesz się",
        "no sobre una que aún estás aprendiendo",
        "não sobre uma que ainda está aprendendo",
    )

    def test_henuz_anlamli_kaliplar_yakalanir(self):
        for text in self.MUST_CATCH:
            with self.subTest(text=text):
                self.assertTrue(_foreign_hit(text), text)

    def test_simdi_anlamli_sozcuk_yesil(self):
        for text in self.MUST_STAY_GREEN:
            with self.subTest(text=text):
                self.assertFalse(_foreign_hit(text), text)


if __name__ == "__main__":
    unittest.main()
