"""OST-116 P2: mağaza kayıtlarının durum notu doğru ve tarihsel belge işaretli.

Yamadaki "14/14 birebir eşit" iddiası main için yanlıştı (main = 1.0.3 paketi,
canlı = 1.0.2). Bu bekçi: 14 listing dosyasının hepsinde tek, doğru `$status`
kaydı bulunur ve eski iddia hiçbirinde yoktur; SALES-OPEN belgesinin başlığı
"TARİHSEL, GEÇERSİZ" ile başlar.

URL çifti (Orchestration kararı 2026-12-03, canlı 1.0.2 geri okuması): her
dosyada `privacyPolicyUrl` dil yollu, `supportUrl` yalnız tr'de `/tr/support`,
kalanda `/en/support`. `$ageRating` tahmini geçersiz sayılır ve canlı kayıt
tarihli olarak yazılır; `$pricing` yalnız okunan kadarını taşır.
"""

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STORE = ROOT / 'docs' / 'store'
# dosya adı -> privacyPolicyUrl yol kodu (canlı App Store kaydındaki kod).
LISTINGS = {
    'listing.json': 'en',
    'listing.ar.json': 'ar',
    'listing.de.json': 'de',
    'listing.es-419.json': 'es-419',
    'listing.fr.json': 'fr',
    'listing.hi.json': 'hi',
    'listing.id.json': 'id',
    'listing.it.json': 'it',
    'listing.ja.json': 'ja',
    'listing.ko.json': 'ko',
    'listing.pl.json': 'pl',
    'listing.pt-BR.json': 'pt-BR',
    'listing.tr-TR.json': 'tr',
    'listing.zh-Hans.json': 'zh-Hans',
}
# Doğru durum notunun taşıması gereken gerçekler.
REQUIRED = (
    '1.0.2',
    '1.0.3',
    'OST-198',
    'DOĞRULANMADI',
    '2026-12-06 11:00',
    'Play listing geri okunmadı',
)
BAD_CLAIMS = ('14/14', 'birebir eşit', 'canlıya eşitlendi')
BAD_STATUS = BAD_CLAIMS + ('canlı teyidi bekliyor',)


def load(name):
    return json.loads((STORE / name).read_text(encoding='utf-8'))


def expected_support(name):
    return (
        'https://yulalab.com/tr/support'
        if name == 'listing.tr-TR.json'
        else 'https://yulalab.com/en/support'
    )


class StoreOst116StatusTest(unittest.TestCase):
    def test_every_listing_has_one_truthful_status(self):
        for name in LISTINGS:
            with self.subTest(dosya=name):
                status = load(name).get('$status')
                self.assertIsInstance(status, str, '`$status` kaydı yok')
                for needle in REQUIRED:
                    self.assertIn(needle, status)
                for bad in BAD_STATUS:
                    self.assertNotIn(bad, status)

    def test_no_listing_claims_live_equality(self):
        for name in LISTINGS:
            with self.subTest(dosya=name):
                text = (STORE / name).read_text(encoding='utf-8')
                for bad in BAD_CLAIMS:
                    self.assertNotIn(bad, text)

    def test_sales_open_doc_is_marked_historical(self):
        first = (STORE / 'SALES-OPEN-REVIEW-AND-SANDBOX.md').read_text(
            encoding='utf-8'
        ).splitlines()[0]
        self.assertTrue(
            first.startswith('# TARİHSEL, GEÇERSİZ — '),
            first[:80],
        )


class StoreOst116UrlPairTest(unittest.TestCase):
    def test_url_pair_matches_live_readback(self):
        for name, code in LISTINGS.items():
            with self.subTest(dosya=name):
                data = load(name)
                self.assertEqual(data.get('supportUrl'), expected_support(name))
                self.assertEqual(
                    data.get('privacyPolicyUrl'),
                    f'https://yulalab.com/{code}/privacy/motion',
                )

    def test_url_why_records_unverified_open_state(self):
        for name in LISTINGS:
            with self.subTest(dosya=name):
                why = load(name).get('$urlWhy')
                self.assertIsInstance(why, str, '`$urlWhy` kaydı yok')
                self.assertIn('2026-12-03', why)
                self.assertIn('DOĞRULANMADI', why)
                self.assertIn('2026-12-06 11:00', why)


class StoreOst116AgeAndPricingTest(unittest.TestCase):
    def test_age_rating_estimate_is_marked_invalid_with_live_record(self):
        age = load('listing.json')['$ageRating']
        self.assertTrue(
            age['expectedTier'].startswith('GEÇERSİZ'), age['expectedTier']
        )
        live = json.dumps(age.get('liveReadback20261203'), ensure_ascii=False)
        for needle in (
            'healthOrWellnessTopics',
            'THIRTEEN_PLUS',
            'TWELVE_PLUS',
            'TWELVE',
            'NONE',
            '12+/13+ farkının nedeni bilinmiyor',
        ):
            self.assertIn(needle, live)
        # Gerekçe metni yeniden yazılmadı: eski liste yerinde.
        self.assertEqual(len(age['rationale']), 8)

    def test_pricing_record_holds_only_what_was_read(self):
        pricing = load('listing.json').get('$pricing')
        self.assertIsInstance(pricing, dict, '`$pricing` kaydı yok')
        text = json.dumps(pricing, ensure_ascii=False)
        for needle in (
            '2026-12-03',
            'ücretsiz',
            'APPROVED',
            'READY_TO_SUBMIT',
            'ACTIVE',
            'Fiyat tutarı OKUNMADI',
        ):
            self.assertIn(needle, text)
        # Tutar uydurulmaz: para birimi ya da ondalıklı fiyat yok.
        self.assertIsNone(re.search(r'\d+[.,]\d{2}\b|\$\d|USD|TRY|EUR', text))

    def test_play_title_not_moved_and_status_says_unread(self):
        # playStore.$title bu PR'da taşınmaz (Play listing okunmadı).
        self.assertNotIn('$title', load('listing.json')['playStore'])


if __name__ == '__main__':
    unittest.main()
