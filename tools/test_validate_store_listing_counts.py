"""OST-209: store listing lesson/test counts must match the one lesson count.

The gate (validate_store_listing_counts.py) compares the numbers in the shipped
store text of the 14 languages with tool/count_lessons.py (OST-180). These tests
use synthetic data (no repository numbers are pinned here) plus one consistency
test against the real tree.
"""

import copy
import unittest

import validate_store_listing_counts as gate

MEASURED = {
    'total': (283, 7),
    'courses': {'gtr': (235, 5), 'ear': (48, 2)},
    'level1': {'gtr': (39, 1), 'ear': (24, 1)},
    'problems': [],
}


def good_listing():
    return {
        'description': (
            'Intro 1 line.\n\n283 lessons and 7 level tests: guitar 235 lessons and 5 level '
            'tests, ear training 48 lessons and 2 level tests.\n\nTools\n3 modes.\n\n'
            'MEMBERSHIP Level 1 of guitar (39 lessons and a level test) and level 1 of ear '
            '(24 lessons and a level test). 14-day trial. Cancel 24 hours before.'
        ),
        'appStore': {
            'name': 'Ostinato',
            'subtitle': 'Guitar practice that listens',
            'promotionalText': '283 lessons and 7 level tests: guitar and ear.',
            'keywords': 'guitar,practice',
        },
        'playStore': {'shortDescription': '283 lessons, 7 tests: guitar and ear'},
    }


class StoreListingCountsTest(unittest.TestCase):
    def errors(self, mutate=None, measured=MEASURED):
        listing = copy.deepcopy(good_listing())
        if mutate:
            mutate(listing)
        return gate.check_listing(listing, measured, 'en')

    def test_expected_sequences_come_from_the_measurement(self):
        seqs = gate.expected_sequences(MEASURED)
        self.assertEqual(seqs['total'], [283, 7])
        self.assertEqual(seqs['full'], [283, 7, 235, 5, 48, 39, 24])
        other = dict(MEASURED, total=(300, 8), courses={'gtr': (250, 6), 'ear': (50, 2)},
                     level1={'gtr': (41, 1), 'ear': (26, 1)})
        self.assertEqual(gate.expected_sequences(other)['full'], [300, 8, 250, 6, 50, 41, 26])

    def test_matching_listing_is_green(self):
        self.assertEqual(self.errors(), [])

    # KIRMIZI önce: the shifted-number sample.
    def test_shifted_total_in_short_description_is_red(self):
        def m(d):
            d['playStore']['shortDescription'] = '284 lessons, 7 tests: guitar and ear'
        errs = self.errors(m)
        self.assertTrue(any('shortDescription' in e for e in errs), errs)

    def test_shifted_total_in_promotional_text_is_red(self):
        def m(d):
            d['appStore']['promotionalText'] = '283 lessons and 8 level tests'
        self.assertTrue(any('promotionalText' in e for e in self.errors(m)))

    def test_shifted_course_count_in_description_is_red(self):
        def m(d):
            d['description'] = d['description'].replace('guitar 235 lessons', 'guitar 236 lessons')
        errs = self.errors(m)
        self.assertTrue(any(e.startswith('en: description') for e in errs), errs)

    def test_missing_number_is_red(self):
        def m(d):
            d['playStore']['shortDescription'] = 'guitar and ear lessons'
        self.assertTrue(any('shortDescription' in e for e in self.errors(m)))

    def test_swapped_order_is_red(self):
        def m(d):
            d['appStore']['promotionalText'] = '7 level tests and 283 lessons'
        self.assertTrue(any('promotionalText' in e for e in self.errors(m)))

    def test_near_miss_extra_number_is_red(self):
        def m(d):
            d['description'] += ' (was 282 lessons)'
        errs = self.errors(m)
        self.assertTrue(any('282' in e and 'description' in e for e in errs), errs)

    def test_near_miss_band_ignores_small_numbers(self):
        # "3 modes" is within 5 of the test counts 5/7 but those are small numbers.
        self.assertEqual(self.errors(), [])

    def test_unsequenced_field_with_a_count_is_red(self):
        for field in ('name', 'subtitle', 'keywords'):
            def m(d, field=field):
                d['appStore'][field] = d['appStore'][field] + ' 283'
            errs = self.errors(m)
            self.assertTrue(any(field in e for e in errs), (field, errs))

    def test_unsequenced_field_with_small_digit_is_green(self):
        def m(d):
            d['appStore']['subtitle'] = '1 note at a time'
        self.assertEqual(self.errors(m), [])

    def test_historical_dollar_blocks_are_not_read(self):
        def m(d):
            d['$releaseCandidate20261021'] = {'courseCounts': '270 lessons and 9 tests'}
            d['$status'] = 'old text: 250 lessons'
        self.assertEqual(self.errors(m), [])

    def test_changed_measurement_makes_current_text_red(self):
        moved = dict(MEASURED, total=(284, 7), courses={'gtr': (236, 5), 'ear': (48, 2)})
        self.assertTrue(self.errors(measured=moved))

    def test_empty_measurement_is_red_not_green(self):
        blind = {'total': (0, 0), 'courses': {}, 'level1': {}, 'problems': []}
        self.assertTrue(gate.check_measurement(blind))
        broken = dict(MEASURED, problems=['gtr/x.json: id is None'])
        self.assertTrue(gate.check_measurement(broken))
        self.assertEqual(gate.check_measurement(MEASURED), [])

    def test_too_few_language_files_is_red(self):
        listings = {f'l{i}': good_listing() for i in range(13)}
        self.assertTrue(any('14' in e for e in gate.check_all(listings, MEASURED)))
        listings['l13'] = good_listing()
        self.assertEqual(gate.check_all(listings, MEASURED), [])

    def test_unclassified_shipped_field_is_red(self):
        fields = dict.fromkeys(list(gate.SEQUENCED) + list(gate.UNSEQUENCED))
        self.assertEqual(gate.check_field_classification(fields), [])
        fields[('appStore', 'newField')] = None
        self.assertTrue(gate.check_field_classification(fields))

    # YENİ-12: README elle sayı yazamaz; aynı tek kaynaktan (tool/count_lessons.py) doğrulanır.
    README_GOOD = (
        'Uygulama: iki kursta 283 ders ve 7 seviye testi; ayrıca 10 duruş dersi, 60 adım, '
        '400 dosya, 14 dil.'
    )

    def test_readme_matching_count_is_green(self):
        self.assertEqual(gate.check_prose(self.README_GOOD, MEASURED, 'README.md'), [])

    def test_readme_hand_written_wrong_lesson_count_is_red(self):
        errs = gate.check_prose(self.README_GOOD.replace('283', '240'), MEASURED, 'README.md')
        self.assertTrue(any('README.md' in e for e in errs), errs)

    def test_readme_near_miss_lesson_count_is_red(self):
        errs = gate.check_prose(self.README_GOOD.replace('283', '285'), MEASURED, 'README.md')
        self.assertTrue(errs)

    def test_readme_wrong_test_count_is_red(self):
        self.assertTrue(gate.check_prose(self.README_GOOD.replace(' 7 seviye', ' 8 seviye'), MEASURED, 'README.md'))

    def test_readme_without_count_is_red(self):
        self.assertTrue(gate.check_prose('Sayı yok.', MEASURED, 'README.md'))

    def test_readme_changes_with_measurement(self):
        moved = dict(MEASURED, total=(284, 7))
        self.assertTrue(gate.check_prose(self.README_GOOD, moved, 'README.md'))

    def test_real_readme_matches_the_lesson_counter(self):
        measured = gate.measure()
        text = gate.README_PATH.read_text('utf-8')
        self.assertEqual(gate.check_prose(text, measured, 'README.md'), [])

    def test_lessons_and_tests_are_published_separately(self):
        measured = gate.measure()
        lessons, tests = measured['total']
        self.assertGreater(lessons, 0)
        self.assertGreater(tests, 0)
        self.assertEqual(gate.expected_sequences(measured)['total'][:2], [lessons, tests])

    # Lehçe çoğul uyumu: 308 -> lekcji (son basamak 8), 24 -> lekcje, 12 -> lekcji.
    def test_pl_plural_rule_picks_the_right_form(self):
        f = gate.pl_noun_form
        self.assertEqual([f(n, 'lekcja') for n in (1, 2, 5, 12, 22, 24, 48, 50, 258, 308)],
                         ['lekcja', 'lekcje', 'lekcji', 'lekcji', 'lekcje', 'lekcje', 'lekcji', 'lekcji', 'lekcji', 'lekcji'])
        self.assertEqual([f(n, 'test') for n in (1, 2, 5, 7, 12)], ['test', 'testy', 'testów', 'testów', 'testów'])

    # #373 inceleme artığı: sınır sayıları (11-14 istisnası, 21 many, 112/122).
    def test_pl_plural_rule_boundaries(self):
        f = gate.pl_noun_form
        got = {n: f(n, 'lekcja') for n in (4, 11, 14, 21, 112, 122)}
        self.assertEqual(got, {4: 'lekcje', 11: 'lekcji', 14: 'lekcji', 21: 'lekcji', 112: 'lekcji', 122: 'lekcje'})
        got = {n: f(n, 'test') for n in (4, 11, 14, 21, 112, 122)}
        self.assertEqual(got, {4: 'testy', 11: 'testów', 14: 'testów', 21: 'testów', 112: 'testów', 122: 'testy'})

    def test_pl_wrong_plural_is_red_only_for_pl(self):
        listing = copy.deepcopy(good_listing())
        listing['appStore']['promotionalText'] = '285 lekcje i 7 testów poziomu: gitara.'
        listing['description'] = listing['description'].replace('283 lessons', '285 lekcje')
        pl = gate.check_listing(listing, MEASURED, 'pl')
        self.assertTrue(any('lekcji' in e for e in pl), pl)
        self.assertFalse(any('lekcji' in e for e in gate.check_listing(listing, MEASURED, 'de')))

    def test_pl_correct_plural_is_green_and_fixer_repairs(self):
        text = '308 lekcje, 7 testów, 24 lekcje, 258 lekcji, 2 testy, 5 testy'
        self.assertEqual(gate.pl_plural_fix(text), '308 lekcji, 7 testów, 24 lekcje, 258 lekcji, 2 testy, 5 testów')
        self.assertEqual(gate.pl_plural_errors(gate.pl_plural_fix(text), 'x'), [])

    def test_selftest_passes(self):
        self.assertEqual(gate.self_test(), 0)

    def test_real_tree_measurement_matches_the_lesson_counter(self):
        measured = gate.measure()
        counter = gate.load_counter()
        reference = counter.measure()
        self.assertEqual(measured['total'], (reference['total']['lessons'], reference['total']['tests']))
        self.assertEqual(measured['problems'], reference['problems'])
        self.assertEqual(gate.check_measurement(measured), [])


if __name__ == '__main__':
    unittest.main()
