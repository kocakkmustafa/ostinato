"""Store keyword byte boundaries and other fields' character limits."""

import copy
import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import validate_store_listing_limits as validator


class StoreListingLimitsTest(unittest.TestCase):
    def errors_for(self, keywords):
        listing = copy.deepcopy(validator._ok_listing())
        listing['appStore']['keywords'] = keywords
        return validator.check(listing, validator.BASE_LIMITS)

    def test_ascii_keywords_at_100_bytes_are_accepted(self):
        self.assertEqual(self.errors_for('a' * 100), [])

    def test_ascii_keywords_over_100_bytes_are_rejected(self):
        self.assertTrue(any('appStore/keywords' in e for e in self.errors_for('a' * 101)))

    def test_multibyte_keywords_at_100_bytes_are_accepted(self):
        self.assertEqual(self.errors_for('ü' * 50), [])

    def test_multibyte_keywords_at_102_bytes_are_rejected(self):
        errors = self.errors_for('ü' * 51)
        self.assertEqual(len(errors), 1)
        self.assertIn('appStore/keywords', errors[0])
        self.assertIn('102 UTF-8 byte', errors[0])
        self.assertIn('100 (+2)', errors[0])

    def test_commas_count_toward_the_keyword_byte_limit(self):
        self.assertEqual(self.errors_for('ü' * 49 + ',a'), [])
        self.assertTrue(self.errors_for('ü' * 49 + ',ü'))

    def test_other_fields_keep_character_limits(self):
        listing = copy.deepcopy(validator._ok_listing())
        listing['appStore']['name'] = 'ü' * 30
        listing['playStore']['shortDescription'] = 'ğ' * 80
        self.assertEqual(validator.check(listing, validator.BASE_LIMITS), [])
        listing['appStore']['name'] += 'ü'
        errors = validator.check(listing, validator.BASE_LIMITS)
        self.assertEqual(len(errors), 1)
        self.assertIn('31 karakter', errors[0])

    def run_main(self, turkish_keywords='ü' * 50, missing_turkish=False,
                 family_limits=None, snapshot_exists=True):
        """`family_limits`: None = aile dosyası yok (CI/temiz klon); sözlük = o sayılarla var."""
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            english = root / 'listing.json'
            turkish = root / 'listing.tr-TR.json'
            snapshot = root / 'snapshot.md'
            family = root / 'family.md'

            def table(values):
                return '\n'.join(f'| `{key}` | **{value}** |' for key, value in values.items())

            if snapshot_exists:
                snapshot.write_text(table(validator.BASE_LIMITS), encoding='utf-8')
            if family_limits is not None:
                family.write_text(table(family_limits), encoding='utf-8')
            listing = validator._ok_listing()
            english.write_text(json.dumps(listing), encoding='utf-8')
            listing['appStore']['keywords'] = turkish_keywords
            if not missing_turkish:
                turkish.write_text(json.dumps(listing), encoding='utf-8')
            output = io.StringIO()
            with patch.object(validator, 'LISTINGS', (english, turkish)), \
                    patch.object(validator, 'LIMITS_SNAPSHOT', snapshot), \
                    patch.object(validator, 'LIMITS_MD', family), \
                    patch.object(validator.sys, 'argv', ['validator']), \
                    contextlib.redirect_stdout(output):
                result = validator.main()
            return result, output.getvalue()

    def test_default_command_checks_both_locales(self):
        result, output = self.run_main()
        self.assertEqual(result, 0)
        self.assertIn('listing.json MEKANİK', output)
        self.assertIn('listing.tr-TR.json MEKANİK', output)

    def test_default_command_rejects_turkish_keyword_overflow(self):
        result, output = self.run_main('ü' * 51)
        self.assertEqual(result, 1)
        self.assertIn('listing.tr-TR.json: ⛔ UZUNLUK', output)
        self.assertIn('102 UTF-8 byte', output)

    def test_clean_clone_without_family_file_uses_repo_snapshot(self):
        result, output = self.run_main(family_limits=None)
        self.assertEqual(result, 0)
        self.assertIn('aile limit dosyası bu makinede yok', output)

    def test_family_file_with_different_numbers_is_drift_and_red(self):
        drifted = dict(validator.BASE_LIMITS)
        drifted['appStore/subtitle'] = 31
        result, output = self.run_main(family_limits=drifted)
        self.assertEqual(result, 1)
        self.assertIn('SAPMA', output)
        self.assertIn('appStore/subtitle', output)

    def test_matching_family_file_is_accepted(self):
        result, _ = self.run_main(family_limits=dict(validator.BASE_LIMITS))
        self.assertEqual(result, 0)

    def test_missing_snapshot_is_blind_not_green(self):
        result, output = self.run_main(snapshot_exists=False)
        self.assertEqual(result, 1)
        self.assertIn('KÖR', output)

    def test_repo_snapshot_parses_every_shipped_field(self):
        limits = validator.parse_limits(validator.LIMITS_SNAPSHOT.read_text(encoding='utf-8'))
        for key in validator.SHIPPED_FIELDS.values():
            self.assertIn(key, limits)

    def test_missing_turkish_listing_does_not_silently_pass(self):
        result, output = self.run_main(missing_turkish=True)
        self.assertEqual(result, 1)
        self.assertIn('beklenen dosya yok:', output)
        self.assertIn('listing.tr-TR.json', output)


if __name__ == '__main__':
    unittest.main()
