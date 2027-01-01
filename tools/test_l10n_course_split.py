"""YENİ-13: per-course language files (red first, then the split)."""
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tool'))
import build_message_ids as bmi  # noqa: E402
import split_l10n_courses as split  # noqa: E402

TAGS = ['ar', 'de', 'en', 'es-419', 'fr', 'hi', 'id', 'it', 'ja', 'ko', 'pl', 'pt-BR', 'tr', 'zh-Hans']

SPLIT = [t for t in TAGS if t not in ('en', 'tr')]  # en/tr stay whole: validate_surface_honesty parity gate


def ids(course):
    return set(bmi.source_pairs(ROOT / 'content' / 'v1' / course).values())


class CourseSplit(unittest.TestCase):
    def test_main_catalog_has_no_pno_only_lesson_ids(self):
        shipped = ids('gtr') | ids('ear') | ids('voc')
        table, _ = bmi.parse(bmi.TABLE.read_text('utf-8'))
        # ids another run-time source spells out (e.g. 'The bass clef') stay in the main catalog
        only = ids('pno') - shipped - split.runtime_used_ids(table)
        self.assertGreater(len(only), 2000)  # not an empty check
        for tag in SPLIT:
            main = json.loads((ROOT / 'assets/l10n' / f'{tag}.json').read_text('utf-8'))['messages']
            self.assertEqual(only & main.keys(), set(), tag)

    def test_split_check_is_deterministic_and_green(self):
        r = subprocess.run([sys.executable, str(ROOT / 'tool/split_l10n_courses.py'), '--check'],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_pno_files_exist_but_are_not_in_pubspec(self):
        pub = (ROOT / 'pubspec.yaml').read_text('utf-8')
        paths = re.findall(r'^\s+- path: (assets/l10n/\S+)$', pub, re.M)
        for c in ('voc', 'pno'):
            self.assertTrue((ROOT / 'assets/l10n' / f'de.{c}.json').exists())
        self.assertEqual([p for p in paths if '.pno.' in p], [])
        for t in ('en', 'tr'):  # whole catalogs: no course files at all
            for c in ('gtr', 'ear', 'voc', 'pno'):
                self.assertFalse((ROOT / 'assets/l10n' / f'{t}.{c}.json').exists(), (t, c))
        # no directory entry: every packaged l10n file is counted one by one
        self.assertFalse([p for p in paths if p.endswith('/')], paths)
        want = {f'assets/l10n/{t}.json' for t in TAGS} | {
            f'assets/l10n/{t}{s}.json' for t in SPLIT for s in ('.gtr', '.ear', '.voc')}
        self.assertEqual(set(paths), want)
        self.assertEqual(len(paths), 50)
        for p in paths:
            self.assertRegex(p, r'^assets/l10n/[^/]+\.json$')  # the flat path .gitleaks.toml covers

    def test_split_is_lossless_and_anchored_to_the_source_in_14_languages(self):
        """YENİ-13 göç kanıtı, içerik büyüdükçe bayatlamayan değişmezlerle (donmuş taban kaldırıldı):
        (1) diskteki dosyalar arasında aynı anahtara farklı değer yok; (2) bölme türetimi birleşimi
        bire bir korur (`--check` ile birlikte: disk == türetim); (3) bağımsız çıpa: ders kaynağındaki
        her kimlik bütün en/tr kataloğunda; her dilin birleşimi en'in alt kümesi ve en'den eksiği
        `--pending` payının (dil başına < 50) altında."""
        derived = split.derive()
        en_keys = split.union('en').keys()
        source = ids('gtr') | ids('ear') | ids('voc') | ids('pno')
        for tag in TAGS:
            names = [f'{tag}.json', *(f'{tag}.{c}.json' for c in ('gtr', 'ear', 'voc', 'pno')
                                      if tag in SPLIT)]
            on_disk = {}
            for f in names:
                part = json.loads((ROOT / 'assets/l10n' / f).read_text('utf-8'))['messages']
                self.assertEqual({k for k in part if k in on_disk and on_disk[k] != part[k]}, set(), f)
                on_disk.update(part)
            rebuilt = {}
            for path, text in derived.items():
                if path.name in names:
                    rebuilt.update(json.loads(text)['messages'])
            self.assertEqual(rebuilt, on_disk, tag)
            self.assertLessEqual(on_disk.keys(), en_keys, tag)
            self.assertLess(len(en_keys - on_disk.keys()), 50, tag)
        for tag in ('en', 'tr'):
            self.assertEqual(source - split.union(tag).keys(), set(), tag)

    def test_course_files_have_no_untranslated_values(self):
        terms = set(json.loads((ROOT / 'test/fixtures/l10n_course_terms.v1.json').read_text('utf-8'))['terms'])
        for course in ('gtr', 'ear', 'voc'):  # shipped in 2.0; pno is gated when it ships
            en = json.loads((ROOT / 'assets/l10n/en.json').read_text('utf-8'))['messages']
            for tag in SPLIT:
                msgs = json.loads((ROOT / 'assets/l10n' / f'{tag}.{course}.json').read_text('utf-8'))['messages']
                same = sorted(v for k, v in msgs.items() if en.get(k) == v and v not in terms)
                self.assertEqual(same, [], f'{tag}.{course}: untranslated (same as en) and not in the term list')

    def test_en_tr_stay_whole_for_the_surface_honesty_gate(self):
        ids_all = set(bmi.source_pairs(ROOT / 'content' / 'v1' / 'gtr').values())
        for tag in ('en', 'tr'):
            msgs = json.loads((ROOT / 'assets/l10n' / f'{tag}.json').read_text('utf-8'))['messages']
            self.assertLessEqual(ids_all, msgs.keys(), tag)

    def test_pending_counts_course_files(self):
        out = subprocess.run([sys.executable, str(ROOT / 'tool/build_message_ids.py'),
                              '--pending', 'content/v1'], capture_output=True, text=True, check=True).stdout
        d = json.loads(out)
        self.assertEqual(d['newIds'], {})
        self.assertTrue(all(v == [] or len(v) < 50 for v in d['missingTranslations'].values()),
                        {k: len(v) for k, v in d['missingTranslations'].items()})


if __name__ == '__main__':
    unittest.main()
