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

    def test_interpolations_normalise_to_numbered_placeholders(self) -> None:
        src = '''final a = 'Hi $name!'; final b = 'x ${y.z('q')} z ${w}'; final c = 'a ' '$d'; final e = 'ok';'''
        self.assertEqual(ids.dart_literals(src), {'Hi {v0}!', 'x {v0} z {v1}', 'q', 'a {v0}', 'ok'})

    def test_literals_inside_an_interpolation_are_found_too(self) -> None:
        src = ("final a = '${localized(c, 'Posture preview.', \"Önizleme.\")} ${localized(c, en, tr)}';"
               "\nfinal b = 'x ${y ? 'deep ${z('deeper')}' : 'no'} end';")
        lits = ids.dart_literals(src)
        for text in ('Posture preview.', 'Önizleme.', 'deeper', 'no'):
            self.assertIn(text, lits)
        self.assertIn('{v0} {v1}', lits)
        self.assertIn('x {v0} end', lits)

    def test_raw_strings_keep_their_dollar(self) -> None:
        self.assertIn('cost $x', ids.dart_literals("final a = r'cost $x';"))

    def test_multiline_adjacent_with_interpolation(self) -> None:
        src = "final a = 'Now: $a, '\n    \"fret ${b.fret}\"\n    ' of 12';"
        self.assertIn('Now: {v0}, fret {v1} of 12', ids.dart_literals(src))

    def test_norm_renumbers_any_placeholder_name_in_order(self) -> None:
        self.assertEqual(ids.norm('{lessons} of {total}, {lessons}'), '{v0} of {v1}, {v2}')
        self.assertEqual(ids.norm('plain'), 'plain')

    def test_triple_quoted(self) -> None:
        src = "final a = '''line one\nline two''';"
        self.assertIn('line one\nline two', ids.dart_literals(src))


class PruneTest(unittest.TestCase):
    def setUp(self) -> None:
        self.text = ids.TABLE.read_text('utf-8')

    @staticmethod
    def _tree(files: dict[str, str]) -> tuple[Path, tempfile.TemporaryDirectory]:
        tmp = tempfile.TemporaryDirectory()
        for rel, body in files.items():
            path = Path(tmp.name, rel)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(body, 'utf-8')
        return Path(tmp.name), tmp

    def test_corpora_split_runtime_from_the_rest_and_skip_the_table_and_catalogs(self) -> None:
        root, tmp = self._tree({
            'lib/a_copy.dart': "const a = ('Used', 'Kullanılan');",
            'lib/app/table.dart': "const t = {('Dead', 'Ölü'): 'x'};",
            'assets/l10n/de.json': json.dumps({'messages': {'k': 'Katalog'}}),
            'assets/content/c.json': json.dumps({'x': {'en': 'Json', 'tr': 'Yaml'}}),
            'packages/p/lib/p.dart': "const p = 'Pkg';",
            'packages/p/test/p_test.dart': "const q = 'PkgTest';",
            'test/t_test.dart': "const t = 'InTest';",
            'docs/note.md': 'prose mentioning DocOnly text',
        })
        self.addCleanup(tmp.cleanup)
        files = sorted(str(p.relative_to(root)) for p in root.rglob('*') if p.is_file())
        runtime, broad = ids.build_corpora(root, files, skip={'lib/app/table.dart'})
        for text in ('Used', 'Kullanılan', 'Json', 'Yaml', 'Pkg'):
            self.assertTrue(runtime.has(text), text)
        for text in ('Dead', 'Katalog', 'PkgTest', 'InTest', 'DocOnly'):
            self.assertFalse(runtime.has(text), text)
        for text in ('InTest', 'PkgTest', 'DocOnly'):
            self.assertTrue(broad.has(text), text)
        for text in ('Dead', 'Katalog'):
            self.assertFalse(broad.has(text), text)

    def test_placeholder_pair_composed_by_interpolation_is_not_an_orphan(self) -> None:
        root, tmp = self._tree({'lib/x.dart': (
            "final t = ('Now: $a, fret ${b.fret}', 'Şimdi: $a, ${b.fret}. perde');")})
        self.addCleanup(tmp.cleanup)
        runtime, broad = ids.build_corpora(root, ['lib/x.dart'], skip=set())
        pairs = {('Now: {v0}, fret {v1}', 'Şimdi: {v0}, {v1}. perde'): 'p1'}
        self.assertEqual(ids.classify(pairs, runtime, broad), {k: {} for k in 'ABCD'} | {'D?': {}})

    def test_classify_four_clusters(self) -> None:
        runtime = ids.Corpus({'Live', 'Canlı', 'Same', 'Yeni', 'Canlı2'})
        broad = ids.Corpus({'OnlyTest', 'SadeceTest', 'Same', 'OldEnHalf'})
        pairs = {
            ('Live', 'Canlı'): 'live',
            ('Gone', 'Gitti'): 'a1',                      # nowhere, no placeholder
            ('Gone {v0}', 'Gitti {v0}'): 'b1',            # nowhere, placeholder
            ('OnlyTest', 'SadeceTest'): 'c1',             # both halves, never at run time
            ('Same', 'Eski'): 'd1',                       # EN still lives; TR changed
            ('Same', 'Yeni'): 'newer',                    # the current pair
            ('OldEnHalf', 'Canlı2'): 'd2',                # TR lives; EN found only in a doc: no successor
        }
        got = ids.classify(pairs, runtime, broad)
        self.assertEqual(got['A'], {('Gone', 'Gitti'): 'a1'})
        self.assertEqual(got['B'], {('Gone {v0}', 'Gitti {v0}'): 'b1'})
        self.assertEqual(got['C'], {('OnlyTest', 'SadeceTest'): 'c1'})
        self.assertEqual(got['D'], {('Same', 'Eski'): ('d1', 'newer')})
        self.assertEqual(got['D?'], {('OldEnHalf', 'Canlı2'): 'd2'})

    def test_prune_ids_takes_only_approved_clusters_and_never_c(self) -> None:
        got = {'A': {('a', 'a'): 'a1'}, 'B': {('b', 'b'): 'b1'}, 'C': {('c', 'c'): 'c1'},
               'D': {('d', 'd'): ('d1', 'n')}, 'D?': {('e', 'e'): 'e1'}}
        self.assertEqual(ids.prune_ids(got, {'A'}), {'a1'})
        self.assertEqual(ids.prune_ids(got, {'A', 'D'}), {'a1', 'd1'})
        with self.assertRaises(ValueError):
            ids.prune_ids(got, {'C'})
        with self.assertRaises(ValueError):
            ids.prune_ids(got, {'D?'})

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
        # OST-272 (H-48): katalog biçimi artık satır başına bir mesaj, girintisiz.
        self.assertEqual(out, json.dumps(json.loads(out), ensure_ascii=False, indent=0,
                                         separators=(',', ':')) + '\n')

    def test_prune_approved_drops_dead_hashes_and_keeps_format(self) -> None:
        text = json.dumps({'$why': 'Neden', 'approved': {'a1': {'etiket': 'ders'}, 'b2': {'etiket': 'kisit'}}},
                          ensure_ascii=False, indent=2) + '\n'
        out = ids.prune_approved(text, {'a1', 'zz'})
        self.assertEqual(json.loads(out), {'$why': 'Neden', 'approved': {'b2': {'etiket': 'kisit'}}})
        self.assertEqual(out, json.dumps(json.loads(out), ensure_ascii=False, indent=2) + '\n')

    def test_dead_approved_are_hashes_no_catalog_carries(self) -> None:
        text = json.dumps({'approved': {'a1': {}, 'b2': {}, 'c3': {}}})
        self.assertEqual(ids.dead_approved(text, {'a1', 'c3', 'x9'}), {'b2'})

    def test_checked_in_approved_list_round_trips(self) -> None:
        text = ids.APPROVED.read_text('utf-8')
        self.assertEqual(ids.prune_approved(text, set()), text)

    def test_every_checked_in_catalog_round_trips(self) -> None:
        for catalog in sorted(ids.L10N.glob('*.json')):
            text = catalog.read_text('utf-8')
            self.assertEqual(ids.prune_catalog(text, set()), text, catalog.name)

    # OST-272 (KARAR H-48): paket çıktısı küçülsün diye katalog biçimi "satır başına bir
    # mesaj, girintisiz ve boşluksuz" (indent=0 + separators=(',',':'), sonda tek \n).
    # Tam tek satır DEĞİL: satır tabanlı diff/blame korunur.
    ONE_PER_LINE = ('{\n"schemaVersion":1,\n"locale":"de",\n"messages":{\n'
                    '"a1":"Eins",\n"c3":"Drei"\n}\n}\n')

    def test_prune_catalog_writes_one_message_per_line_without_indent(self) -> None:
        text = json.dumps({'schemaVersion': 1, 'locale': 'de',
                           'messages': {'a1': 'Eins', 'b2': 'Zwei', 'c3': 'Drei'}},
                          ensure_ascii=False, indent=2) + '\n'
        self.assertEqual(ids.prune_catalog(text, {'b2'}), self.ONE_PER_LINE)

    def test_prune_catalog_keeps_non_ascii_unescaped(self) -> None:
        text = json.dumps({'messages': {'a1': 'Merhaba şğı 日本語'}}, ensure_ascii=False) + '\n'
        out = ids.prune_catalog(text, set())
        self.assertIn('Merhaba şğı 日本語', out)  # ayırıcıdan bağımsız: \u kaçışı yok
        self.assertNotIn('\\u', out)
        self.assertIn('"a1":"Merhaba şğı 日本語"', out)

    def test_checked_in_catalogs_use_one_message_per_line_format(self) -> None:
        catalogs = sorted(ids.L10N.glob('*.json'))
        self.assertEqual(len(catalogs), 14)
        for catalog in catalogs:
            text = catalog.read_text('utf-8')
            self.assertEqual(
                text,
                json.dumps(json.loads(text), ensure_ascii=False, indent=0,
                           separators=(',', ':')) + '\n',
                catalog.name)
            lines = text.split('\n')
            self.assertGreater(len(lines), 100, f'{catalog.name}: tek satır olmamalı')
            self.assertFalse([n for n, l in enumerate(lines, 1) if l[:1] in (' ', '\t')],
                             f'{catalog.name}: girinti kalmamalı')
            self.assertTrue(text.endswith('}\n') and not text.endswith('\n\n'), catalog.name)

    def test_catalog_writer_keeps_content_and_key_order_for_every_catalog(self) -> None:
        for catalog in sorted(ids.L10N.glob('*.json')):
            text = catalog.read_text('utf-8')
            before, after = json.loads(text), json.loads(ids.prune_catalog(text, set()))
            self.assertEqual(after, before, catalog.name)
            self.assertEqual(list(after), list(before), catalog.name)
            self.assertEqual(list(after['messages']), list(before['messages']), catalog.name)

    def test_promise_approved_file_stays_indented(self) -> None:
        # KARAR H-48: yalnız pakete giren 14 dil dosyası sıkışır; onaylı liste paketlenmez.
        text = ids.APPROVED.read_text('utf-8')
        self.assertTrue(text.startswith('{\n  "'), 'l10n_promise_approved.v1.json girintili kalır')
        self.assertEqual(ids.prune_approved(text, set()), text)


if __name__ == '__main__':
    unittest.main()
