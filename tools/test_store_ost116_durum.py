"""OST-116 P2: mağaza kayıtlarının durum notu doğru ve tarihsel belge işaretli.

Yamadaki "14/14 birebir eşit" iddiası main için yanlıştı (main = 1.0.3 paketi,
canlı = 1.0.2). Bu bekçi: 14 listing dosyasının hepsinde tek, doğru `$status`
kaydı bulunur ve eski iddia hiçbirinde yoktur; SALES-OPEN belgesinin başlığı
"TARİHSEL, GEÇERSİZ" ile başlar.
"""

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STORE = ROOT / 'docs' / 'store'
LISTINGS = ['listing.json'] + [
    f'listing.{lang}.json'
    for lang in (
        'ar', 'de', 'es-419', 'fr', 'hi', 'id', 'it', 'ja', 'ko', 'pl',
        'pt-BR', 'tr-TR', 'zh-Hans',
    )
]
# Doğru durum notunun taşıması gereken üç gerçek.
REQUIRED = ('1.0.2', '1.0.3', 'OST-198')
BAD_CLAIMS = ('14/14', 'birebir eşit', 'canlıya eşitlendi')


class StoreOst116StatusTest(unittest.TestCase):
    def test_every_listing_has_one_truthful_status(self):
        for name in LISTINGS:
            with self.subTest(dosya=name):
                data = json.loads((STORE / name).read_text(encoding='utf-8'))
                status = data.get('$status')
                self.assertIsInstance(status, str, '`$status` kaydı yok')
                for needle in REQUIRED:
                    self.assertIn(needle, status)
                for bad in BAD_CLAIMS:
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


if __name__ == '__main__':
    unittest.main()
