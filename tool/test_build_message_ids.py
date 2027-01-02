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

    def test_corpora_leave_out_the_folders_of_new_courses(self) -> None:
        # Else a word in a new course's file would move a text of the shared catalogs.
        code = ids.new_course_folders()[0]
        root, tmp = self._tree({
            f'{code}l.json': json.dumps({'x': {'en': 'Reading', 'tr': 'Okuma'}}),
            f'{code}review/READING.md': 'Tuning peg direction',
        })
        self.addCleanup(tmp.cleanup)
        files = sorted(str(p.relative_to(root)) for p in root.rglob('*') if p.is_file())
        for corpus in ids.build_corpora(root, files, skip=set()):
            for text in ('Reading', 'Tuning peg direction'):
                self.assertFalse(corpus.has(text), text)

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

    def test_checked_in_table_has_no_cluster_a_orphan(self) -> None:
        """YENİ-55: OST-279 küme A (hiçbir yerde geçmeyen kimlik) 0 olmalı."""
        pairs, _ = ids.parse(ids.TABLE.read_text('utf-8'))
        runtime, broad = ids.build_corpora(
            ids.APP, ids._tracked_files(), skip={ids.TABLE.relative_to(ids.APP).as_posix()})
        orphans = sorted(ids.classify(pairs, runtime, broad)['A'].values())
        self.assertEqual(orphans, [])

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
        # YENİ-13: 14 main catalogs + 12 files each (en/tr stay whole) for gtr, ear, voc, pno (assets/l10n/<tag>.<course>.json)
        self.assertEqual(len([c for c in catalogs if '.' not in c.stem]), 14)
        # A new course brings its own 12 once its lesson folder is there.
        new = sum((ids.APP / f).is_dir() for f in ids.new_course_folders())
        self.assertEqual(len(catalogs), 62 + 12 * new)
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


class IdsFilePruneTest(unittest.TestCase):
    """OST-279 PR-0: `--prune --ids-file` removes only the listed ids of the
    SELECTED clusters. A mini repository (temp table, catalogs, approved list)
    with the corpora faked so every cluster exists; the real files are never
    touched."""

    LIVE = ('Live', 'Canlı')
    PAIRS = {
        'a1': ('Gone', 'Gitti'),                     # A
        'a2': ('Gone2', 'Gitti2'),                   # A
        'b1': ('Gone {v0}', 'Gitti {v0}'),           # B
        'c1': ('OnlyTest', 'SadeceTest'),            # C
        'd1': ('Same', 'Eski'),                      # D (heir below)
        'q1': ('OldEn', 'Canlı2'),                   # D?
        'live': ('Live', 'Canlı'),
        'heir': ('Same', 'Yeni'),
    }

    def setUp(self) -> None:
        import contextlib
        import io
        from unittest import mock
        self._contextlib, self._io = contextlib, io
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.id_of = {k: ids.message_id(*p) for k, p in self.PAIRS.items()}
        plural = ids.parse(ids.TABLE.read_text('utf-8'))[1]
        table = self.root / 'lib' / 'app' / 'app_message_ids.dart'
        table.parent.mkdir(parents=True)
        table.write_text(ids.render({p: self.id_of[k] for k, p in self.PAIRS.items()}, plural), 'utf-8')
        l10n = self.root / 'assets' / 'l10n'
        l10n.mkdir(parents=True)
        for tag in ('de', 'en'):
            messages = {self.id_of[k]: f'{tag}-{k}' for k in self.PAIRS}
            (l10n / f'{tag}.json').write_text(
                ids.dump_catalog({'schemaVersion': 1, 'locale': tag, 'messages': messages}), 'utf-8')
        approved = self.root / 'approved.json'
        approved.write_text(json.dumps({'approved': {self.id_of['a1']: {'etiket': 'ders'}}},
                                       ensure_ascii=False, indent=2) + '\n', 'utf-8')
        runtime = ids.Corpus({'Live', 'Canlı', 'Same', 'Yeni', 'Canlı2'})
        broad = ids.Corpus({'OnlyTest', 'SadeceTest', 'Same', 'OldEn'})
        for target, value in (('TABLE', table), ('L10N', l10n), ('APPROVED', approved),
                              ('APP', self.root)):
            p = mock.patch.object(ids, target, value)
            p.start()
            self.addCleanup(p.stop)
        for name, value in (('build_corpora', lambda *a, **k: (runtime, broad)),
                            ('_tracked_files', lambda: [])):
            p = mock.patch.object(ids, name, value)
            p.start()
            self.addCleanup(p.stop)
        self.table, self.l10n, self.approved = table, l10n, approved

    # -- helpers -----------------------------------------------------------
    def _snapshot(self) -> dict[str, bytes]:
        files = [self.table, self.approved, *sorted(self.l10n.glob('*.json'))]
        return {f.name: f.read_bytes() for f in files}

    def _write(self, body: str) -> Path:
        path = self.root / 'ids.json'
        path.write_text(body, 'utf-8')
        return path

    def _ids_file(self, *keys: str) -> Path:
        return self._write(json.dumps([self.id_of[k] for k in keys]))

    def _run(self, *argv: str) -> tuple[int, str, str]:
        out, err = self._io.StringIO(), self._io.StringIO()
        code = 0
        with self._contextlib.redirect_stdout(out), self._contextlib.redirect_stderr(err):
            try:
                code = ids.main(list(argv))
            except SystemExit as e:
                code = e.code if isinstance(e.code, int) else 1
        return code, out.getvalue(), err.getvalue()

    def _table_ids(self) -> set[str]:
        return set(ids.parse(self.table.read_text('utf-8'))[0].values())

    def _refused(self, message: str, *argv: str) -> None:
        before = self._snapshot()
        code, _out, err = self._run(*argv)
        self.assertNotEqual(code, 0, argv)
        self.assertIn(message, err)
        self.assertEqual(self._snapshot(), before, 'a refused run writes nothing')

    # -- tests -------------------------------------------------------------
    def test_fixture_has_every_cluster(self) -> None:
        got = ids.classify(ids.parse(self.table.read_text('utf-8'))[0], *ids.build_corpora())
        self.assertEqual({k: sorted(v.values(), key=str) for k, v in got.items() if k != 'D'},
                         {'A': sorted([self.id_of['a1'], self.id_of['a2']]),
                          'B': [self.id_of['b1']], 'C': [self.id_of['c1']],
                          'D?': [self.id_of['q1']]})
        self.assertEqual(list(got['D'].values()), [(self.id_of['d1'], self.id_of['heir'])])

    def test_subset_of_the_selected_cluster_is_pruned_intersection_not_union(self) -> None:
        code, _out, _err = self._run('--prune', '--clusters', 'A', '--ids-file',
                                     str(self._ids_file('a1')))
        self.assertEqual(code, 0)
        self.assertEqual(self._table_ids(), set(self.id_of.values()) - {self.id_of['a1']})
        for catalog in self.l10n.glob('*.json'):
            messages = json.loads(catalog.read_text('utf-8'))['messages']
            self.assertNotIn(self.id_of['a1'], messages, catalog.name)
            self.assertEqual(len(messages), len(self.PAIRS) - 1, catalog.name)
            self.assertIn(self.id_of['a2'], messages, 'a2 is cluster A but not listed: stays')
        self.assertEqual(json.loads(self.approved.read_text('utf-8'))['approved'], {},
                         'the dead approved hash of the pruned id goes too')

    def test_catalog_layout_stays_one_message_per_line_after_a_subset_prune(self) -> None:
        code, _o, _e = self._run('--prune', '--clusters', 'A', '--ids-file',
                                 str(self._ids_file('a2')))
        self.assertEqual(code, 0)
        for catalog in self.l10n.glob('*.json'):
            text = catalog.read_text('utf-8')
            self.assertNotIn(self.id_of['a2'], json.loads(text)['messages'], catalog.name)
            self.assertEqual(text, ids.dump_catalog(json.loads(text)), catalog.name)

    def test_two_clusters_and_several_ids(self) -> None:
        code, _o, _e = self._run('--prune', '--clusters', 'A,B,D', '--ids-file',
                                 str(self._ids_file('a2', 'b1', 'd1')))
        self.assertEqual(code, 0)
        self.assertEqual(self._table_ids(),
                         set(self.id_of.values()) - {self.id_of[k] for k in ('a2', 'b1', 'd1')})

    def test_id_outside_the_selected_clusters_is_refused(self) -> None:
        self._refused('not in the selected clusters', '--prune', '--clusters', 'A',
                      '--ids-file', str(self._ids_file('a1', 'b1')))

    def test_cluster_c_id_is_never_pruned_even_with_every_cluster_selected(self) -> None:
        self._refused('cluster C (never pruned)', '--prune', '--clusters', 'A,B,D', '--ids-file',
                      str(self._ids_file('a1', 'c1')))

    def test_cluster_d_question_id_is_never_pruned(self) -> None:
        self._refused('cluster D? (never pruned)', '--prune', '--clusters', 'A,B,D', '--ids-file',
                      str(self._ids_file('q1')))

    def test_duplicate_id_is_refused(self) -> None:
        self._refused('duplicate', '--prune', '--clusters', 'A', '--ids-file',
                      str(self._ids_file('a1', 'a1')))

    def test_unknown_id_is_refused(self) -> None:
        path = self._write(json.dumps(['0123456789abcdef']))
        self._refused('unknown id', '--prune', '--clusters', 'A', '--ids-file', str(path))

    def test_broken_files_are_refused(self) -> None:
        cases = {
            'empty': ('[]', 'empty'),
            'zero bytes': ('', 'not valid JSON'),
            'not json': ('{oops', 'not valid JSON'),
            'object': ('{"ids": []}', 'must be a JSON array'),
            'number': ('[1]', 'not a 16-digit hex id'),
            'short hex': ('["abc"]', 'not a 16-digit hex id'),
            'upper hex': ('["0123456789ABCDEF"]', 'not a 16-digit hex id'),
        }
        for name, (body, message) in cases.items():
            with self.subTest(name):
                self._refused(message, '--prune', '--clusters', 'A', '--ids-file',
                              str(self._write(body)))

    def test_missing_file_is_refused(self) -> None:
        self._refused('cannot read', '--prune', '--clusters', 'A', '--ids-file',
                      str(self.root / 'nope.json'))

    def test_ids_file_needs_clusters(self) -> None:
        self._refused('needs --clusters', '--prune', '--ids-file', str(self._ids_file('a1')))

    def test_without_ids_file_the_old_behaviour_is_the_same(self) -> None:
        code, _o, _e = self._run('--prune', '--clusters', 'A')
        self.assertEqual(code, 0)
        self.assertEqual(self._table_ids(),
                         set(self.id_of.values()) - {self.id_of['a1'], self.id_of['a2']})
        before = self._snapshot()
        code, _o, err = self._run('--prune')
        self.assertNotEqual(code, 0)
        self.assertIn('--prune removes nothing unless', err)
        self.assertEqual(self._snapshot(), before)

    def test_dry_run_with_ids_file_reports_and_writes_nothing(self) -> None:
        before = self._snapshot()
        code, out, _e = self._run('--prune', '--dry-run', '--clusters', 'A', '--ids-file',
                                  str(self._ids_file('a1')))
        self.assertEqual(code, 0)
        self.assertEqual(self._snapshot(), before)
        report = json.loads(out)
        self.assertEqual((report['dryRun'], report['wouldRemove'], report['selectedClusters']),
                         (True, 1, ['A']))
        self.assertEqual(report['tableAfter'], len(self.PAIRS) - 1)

    def test_dry_run_still_validates_the_ids_file(self) -> None:
        self._refused('not in the selected clusters', '--prune', '--dry-run', '--clusters', 'A',
                      '--ids-file', str(self._ids_file('b1')))

    def test_select_ids_is_the_intersection(self) -> None:
        classes = {'A': {('a', 'a'): 'a1', ('x', 'x'): 'a2'}, 'B': {}, 'C': {('c', 'c'): 'c1'},
                   'D': {}, 'D?': {}}
        self.assertEqual(ids.select_ids(classes, {'A'}, ['a1']), {'a1'})
        with self.assertRaises(ValueError):
            ids.select_ids(classes, {'A'}, ['c1'])


class InventoryTest(unittest.TestCase):
    """O2-JOINFILES: the pinned lines that replaced the one pinned number."""

    def setUp(self) -> None:
        self.pairs = ids.parse(ids.TABLE.read_text('utf-8'))[0]
        self.by_id = {mid: pair for pair, mid in self.pairs.items()}
        self.pinned = [line for line in ids.INVENTORY.read_text('utf-8').split('\n')
                       if line and not line.startswith('#')]

    def test_the_lines_add_up_to_the_table(self) -> None:
        self.assertEqual(ids.check_inventory(self.pairs), [])
        total = sum(int(line.split(' ')[1]) if ' ' in line else 1 for line in self.pinned)
        self.assertEqual(total, len(self.pairs))

    def test_a_lost_text_without_a_source_file_is_named(self) -> None:
        lost = next(line for line in self.pinned if ' ' not in line)
        del self.pairs[self.by_id[lost]]
        self.assertIn(f'- {lost}', ids.check_inventory(self.pairs))

    def test_a_lost_text_of_a_source_file_changes_its_line(self) -> None:
        pair = next(iter(ids.source_pairs(ids.APP / 'content/ui/tuner.json')))
        del self.pairs[pair]
        errors = ids.check_inventory(self.pairs)
        self.assertEqual(len(errors), 3, errors)  # heading, the old line, the new line

    def test_an_extra_text_is_named(self) -> None:
        extra = ('Nobody asked for {v0}', 'Kimse {v0} istemedi')
        self.pairs[extra] = ids.message_id(*extra)
        self.assertIn(f'+ {ids.message_id(*extra)}', ids.check_inventory(self.pairs))

    def test_one_text_out_and_another_in_is_red_too(self) -> None:
        lost = next(line for line in self.pinned if ' ' not in line)
        del self.pairs[self.by_id[lost]]
        self.pairs[('Extra', 'Fazla')] = ids.message_id('Extra', 'Fazla')
        self.assertEqual(len(ids.check_inventory(self.pairs)), 3)

    def test_a_missing_or_reordered_inventory_is_red(self) -> None:
        from unittest import mock
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'inventory.txt'
            with mock.patch.object(ids, 'INVENTORY', path):
                self.assertTrue(ids.check_inventory(self.pairs))
                path.write_text(ids.render_inventory(self.pinned[::-1]), 'utf-8')
                self.assertEqual(ids.check_inventory(self.pairs)[1:],
                                 ['order or layout of the inventory'])

    def test_check_on_the_command_line_reads_the_inventory(self) -> None:
        import contextlib
        import io
        from unittest import mock
        with tempfile.TemporaryDirectory() as tmp, contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(ids.main(['--check']), 0)
            with mock.patch.object(ids, 'INVENTORY', Path(tmp) / 'none.txt'):
                self.assertEqual(ids.main(['--check']), 1)


class JoinTest(unittest.TestCase):
    """--join in a small real repository with a merge that stopped on conflicts."""

    BASE = {('Live', 'Canlı'): 'live', ('Old', 'Eski'): 'old', ('Gone', 'Gitti'): 'gone'}

    def setUp(self) -> None:
        import contextlib
        import io
        from unittest import mock
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.table = self.root / 'lib' / 'app' / 'app_message_ids.dart'
        self.catalog = self.root / 'assets' / 'l10n' / 'de.json'
        self.table.parent.mkdir(parents=True)
        self.catalog.parent.mkdir(parents=True)
        self.plural = ids.parse(ids.TABLE.read_text('utf-8'))[1]
        for name, value in (('APP', self.root), ('TABLE', self.table)):
            p = mock.patch.object(ids, name, value)
            p.start()
            self.addCleanup(p.stop)
        self.out = io.StringIO()
        for redirect in (contextlib.redirect_stdout, contextlib.redirect_stderr):
            c = redirect(self.out)
            c.__enter__()
            self.addCleanup(c.__exit__, None, None, None)

    def _git(self, *args: str, ok: bool = True) -> None:
        import subprocess
        subprocess.run(['git', '-C', str(self.root), '-c', 'user.name=t', '-c', 'user.email=t@example.invalid',
                        '-c', 'commit.gpgsign=false', *args], check=ok, capture_output=True)

    def _commit(self, texts: dict) -> None:
        self.table.write_text(ids.render({p: ids.message_id(*p) for p in texts}, self.plural), 'utf-8')
        self.catalog.write_text(ids.dump_catalog(
            {'schemaVersion': 1, 'locale': 'de',
             'messages': {ids.message_id(*p): t for p, t in texts.items()}}), 'utf-8')
        self._git('add', '-A')
        self._git('commit', '-qm', 'texts')

    def _merge(self, ours: dict, theirs: dict) -> int:
        self._git('init', '-q', '-b', 'ours')
        self._commit(self.BASE)
        self._git('checkout', '-qb', 'theirs')
        self._commit(theirs)
        self._git('checkout', '-q', 'ours')
        self._commit(ours)
        self._git('merge', '--no-edit', 'theirs', ok=False)
        self.assertIn('<<<<<<<', self.catalog.read_text('utf-8'))
        return ids.main(['--join'])

    def test_both_sides_are_kept_and_a_removed_text_stays_out(self) -> None:
        ours = {('Live', 'Canlı'): 'live', ('Old', 'Eski'): 'old', ('Mine', 'Benim'): 'mine'}
        theirs = {**self.BASE, ('Old', 'Eski'): 'better', ('Theirs', 'Onların'): 'theirs'}
        self.assertEqual(self._merge(ours, theirs), 0, self.out.getvalue())
        want = {('Live', 'Canlı'): 'live', ('Old', 'Eski'): 'better',
                ('Mine', 'Benim'): 'mine', ('Theirs', 'Onların'): 'theirs'}
        text = self.table.read_text('utf-8')
        self.assertEqual(ids.check(text), [])
        self.assertEqual(set(ids.parse(text)[0]), set(want))
        self.assertEqual(json.loads(self.catalog.read_text('utf-8'))['messages'],
                         {ids.message_id(*p): t for p, t in want.items()})

    def test_a_new_text_keeps_the_place_it_has_on_its_side(self) -> None:
        base = {'a': 1, 'b': 2, 'c': 3}
        joined, clash = ids.join_maps([base], {**base, 'mine': 4}, {'x': 9, 'a': 1, 'y': 8, 'z': 7, 'b': 2, 'c': 3})
        self.assertEqual((list(joined), clash), (['x', 'a', 'y', 'z', 'b', 'c', 'mine'], []))

    def test_a_text_changed_on_both_sides_stays_ours_and_is_listed(self) -> None:
        mine = {**self.BASE, ('Old', 'Eski'): 'a', ('Mine', 'Benim'): 'mine'}
        self.assertEqual(self._merge(mine, {**self.BASE, ('Old', 'Eski'): 'b'}), 1)
        old = ids.message_id('Old', 'Eski')
        self.assertIn(f'de {old} in de.json, written: ours\n  ours:   "a"\n  theirs: "b"', self.out.getvalue())
        self.assertEqual(json.loads(self.catalog.read_text('utf-8'))['messages'],
                         {ids.message_id(*p): t for p, t in mine.items()})

    def test_a_translation_corrected_here_and_removed_there_is_no_open_point(self) -> None:
        ours = {('Live', 'Canlı'): 'live', ('Old', 'Eski'): 'old', ('Mine', 'Benim'): 'mine'}
        theirs = {**self.BASE, ('Gone', 'Gitti'): 'corrected', ('Theirs', 'Onların'): 'theirs'}
        self.assertEqual(self._merge(ours, theirs), 0, self.out.getvalue())
        self.assertNotIn(ids.message_id('Gone', 'Gitti'), self.catalog.read_text('utf-8'))
        # Named, because the other side may have begun to use it.
        self.assertIn('1 texts are out because one side removed them', self.out.getvalue())
        self.assertIn(f'{ids.message_id("Gone", "Gitti")} ["Gone", "Gitti"]', self.out.getvalue())

    def test_a_correction_survives_when_the_other_side_moves_the_text(self) -> None:
        course = self.catalog.with_name('de.voc.json')
        moved = ids.message_id('Old', 'Eski')
        self._git('init', '-q', '-b', 'ours')
        self._commit(self.BASE)
        self._git('checkout', '-qb', 'theirs')
        data = json.loads(self.catalog.read_text('utf-8'))
        course.write_text(ids.dump_catalog({**data, 'messages': {moved: data['messages'].pop(moved)}}), 'utf-8')
        self.catalog.write_text(ids.dump_catalog(data), 'utf-8')
        self._git('add', '-A')
        self._git('commit', '-qm', 'moved')
        self._git('checkout', '-q', 'ours')
        self._commit({**self.BASE, ('Old', 'Eski'): 'better'})
        self._git('merge', '--no-commit', '--no-ff', 'theirs', ok=False)
        self.assertEqual(ids.main(['--join']), 0, self.out.getvalue())
        self.assertNotIn(moved, json.loads(self.catalog.read_text('utf-8'))['messages'])
        self.assertEqual(json.loads(course.read_text('utf-8'))['messages'], {moved: 'better'})

    def test_without_an_open_merge_nothing_is_written(self) -> None:
        self._git('init', '-q', '-b', 'ours')
        self._commit(self.BASE)
        before = self.catalog.read_bytes()
        self.assertEqual(ids.main(['--join']), 1)
        self.assertIn('no merge is open', self.out.getvalue())
        self.assertEqual(self.catalog.read_bytes(), before)


if __name__ == '__main__':
    unittest.main()
