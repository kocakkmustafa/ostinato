"""Negative controls for the message-id table generator; no SDK required."""
from __future__ import annotations

import json
import re
import tempfile
import unittest
from pathlib import Path

import build_message_ids as ids


class BuildMessageIdsTest(unittest.TestCase):
    def setUp(self) -> None:
        self.text = ids.TABLE.read_text('utf-8')

    def test_checked_in_table_is_reproduced(self) -> None:
        self.assertEqual(ids.check(self.text), [])

    def test_known_pair_keeps_its_id(self) -> None:
        self.assertEqual(ids.message_id('Bass', 'Fa'), '00214a2c61b8d1a2')

    def test_tampered_id_is_rejected(self) -> None:
        bad = self.text.replace('"00214a2c61b8d1a2",', '"00214a2c61b8d1a3",', 1)
        self.assertIn('00214a2c61b8d1a3: id does not match sha256 of its pair',
                      ids.check(bad))

    def test_hand_edit_is_rejected(self) -> None:
        bad = self.text.replace('};\n', '  // note\n};\n', 1)
        with self.assertRaises(ValueError):
            ids.check(bad)

    def test_escapes_round_trip(self) -> None:
        pairs, plural = ids.parse(self.text)
        en, tr = 'Say "do"\nthen $1 \\ ok', 'Söyle "do"\nsonra $1 \\ tamam'
        pairs[(en, tr)] = ids.message_id(en, tr)
        again, _ = ids.parse(ids.render(pairs, plural))
        self.assertEqual(again[(en, tr)], ids.message_id(en, tr))

    def test_pending_lists_new_ids_and_missing_locales(self) -> None:
        pairs, _ = ids.parse(self.text)
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, 'a.json').write_text(json.dumps(
                {'title': {'en': 'Bass', 'tr': 'Fa'},
                 'goal': {'en': 'Brand new', 'tr': 'Yepyeni'}}), 'utf-8')
            out = ids.pending(pairs, ids.source_pairs(Path(tmp)))
        new = ids.message_id('Brand new', 'Yepyeni')
        self.assertEqual(list(out['newIds']), [new])
        self.assertEqual(len(out['missingTranslations']), 12)
        self.assertIn(new, out['missingTranslations']['de'])
        self.assertNotIn('00214a2c61b8d1a2', out['missingTranslations']['de'])


class DartLiteralsTest(unittest.TestCase):
    """OST-137: which strings does the Dart code spell out?"""

    def test_plain_double_and_adjacent_literals(self) -> None:
        src = '''const a = ('Hello "x"', "Merhaba");\nfinal b = 'one '\n    'two';'''
        lits = ids.dart_literals(src)
        self.assertIn('Hello "x"', lits)
        self.assertIn('Merhaba', lits)
        self.assertIn('one two', lits)
        self.assertNotIn('one ', lits)

    def test_escapes_and_raw_strings(self) -> None:
        src = r"""final a = 'it\'s \$5\n'; final b = r'a\nb'; final c = 'tab\t';"""
        lits = ids.dart_literals(src)
        self.assertIn("it's $5\n", lits)
        self.assertIn('a\\nb', lits)
        self.assertIn('tab\t', lits)

    def test_comments_are_not_literals(self) -> None:
        src = '''// 'line comment'\n/* "block comment" */\nfinal a = 'real'; // it's fine'''
        self.assertEqual(ids.dart_literals(src), {'real'})

    def test_interpolated_runs_are_dynamic(self) -> None:
        src = '''final a = 'Hi $name!'; final b = 'x ${y} z'; final c = 'a ' '$d'; final e = 'ok';'''
        self.assertEqual(ids.dart_literals(src), {'ok'})

    def test_the_table_file_itself_is_never_a_source(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, 'a_copy.dart').write_text("const a = ('Used', 'Kullanılan');", 'utf-8')
            Path(tmp, 'table.dart').write_text("const t = {('Dead', 'Ölü'): 'x'};", 'utf-8')
            lits = ids.dart_root_literals(Path(tmp), exclude=Path(tmp, 'table.dart'))
        self.assertEqual(lits, {'Used', 'Kullanılan'})

    def test_triple_quoted(self) -> None:
        src = "final a = '''line one\nline two''';"
        self.assertIn('line one\nline two', ids.dart_literals(src))


class PruneTest(unittest.TestCase):
    def setUp(self) -> None:
        self.text = ids.TABLE.read_text('utf-8')

    def test_orphans_are_pairs_whose_texts_no_source_spells_out(self) -> None:
        pairs = {('A', 'a'): '1', ('B', 'b'): '2', ('C', 'c'): '3', ('D', 'd'): '4'}
        strings = {'A', 'a', 'B', 'b', 'C'}
        self.assertEqual(ids.orphans(pairs, strings), {('C', 'c'): '3', ('D', 'd'): '4'})

    def test_halves_may_come_from_different_sources_but_both_must_exist(self) -> None:
        # EN from a JSON catalog, TR from a Dart map: the pair is composed at run time.
        pairs = {('Same', 'Aynı'): '1'}
        self.assertEqual(ids.orphans(pairs, {'Same'}), pairs)
        self.assertEqual(ids.orphans(pairs, {'Same', 'Aynı'}), {})

    def test_json_strings_collects_every_string_value(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, 'a.json').write_text(json.dumps(
                {'x': {'en': 'One', 'tr': 'Bir'}, 'list': ['Two', {'k': 'Three'}], 'n': 3}), 'utf-8')
            self.assertEqual(ids.json_strings(Path(tmp)), {'One', 'Bir', 'Two', 'Three'})

    def test_prune_table_drops_ids_and_keeps_the_rest_reproducible(self) -> None:
        pairs, plural = ids.parse(self.text)
        victim = next(iter(pairs.items()))
        out = ids.prune_table(self.text, {victim[1]})
        again, _ = ids.parse(out)
        self.assertNotIn(victim[0], again)
        self.assertEqual(len(again), len(pairs) - 1)
        self.assertEqual(ids.check(out), [])

    def test_prune_table_refuses_a_plural_source_id(self) -> None:
        _, plural = ids.parse(self.text)
        plural_id = re.search(r'^  "([0-9a-f]{16})": \{"enOne"', plural, re.M)[1]
        with self.assertRaises(ValueError):
            ids.prune_table(self.text, {plural_id})

    def test_prune_catalog_removes_only_listed_keys_and_keeps_format(self) -> None:
        text = json.dumps({'schemaVersion': 1, 'locale': 'de',
                           'messages': {'a1': 'Eins', 'b2': 'Zwei', 'c3': 'Drei'}},
                          ensure_ascii=False, indent=2) + '\n'
        out = ids.prune_catalog(text, {'b2', 'zz'})
        self.assertEqual(json.loads(out)['messages'], {'a1': 'Eins', 'c3': 'Drei'})
        self.assertTrue(out.endswith('\n'))
        self.assertEqual(out, json.dumps(json.loads(out), ensure_ascii=False, indent=2) + '\n')

    def test_every_checked_in_catalog_round_trips(self) -> None:
        for catalog in sorted(ids.L10N.glob('*.json')):
            text = catalog.read_text('utf-8')
            self.assertEqual(ids.prune_catalog(text, set()), text, catalog.name)


if __name__ == '__main__':
    unittest.main()
