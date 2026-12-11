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

TAGS = ['ar', 'de', 'en', 'es-419', 'fr', 'hi', 'id', 'it', 'ja', 'ko', 'pl', 'pt-BR', 'tr', 'zh-Hans']


def ids(course):
    return set(bmi.source_pairs(ROOT / 'content' / 'v1' / course).values())


class CourseSplit(unittest.TestCase):
    def test_main_catalog_has_no_voc_pno_only_lesson_ids(self):
        shipped = ids('gtr') | ids('ear')
        only = (ids('voc') | ids('pno')) - shipped
        self.assertGreater(len(only), 5000)
        for tag in TAGS:
            main = json.loads((ROOT / 'assets/l10n' / f'{tag}.json').read_text('utf-8'))['messages']
            self.assertEqual(only & main.keys(), set(), tag)

    def test_split_check_is_deterministic_and_green(self):
        r = subprocess.run([sys.executable, str(ROOT / 'tool/split_l10n_courses.py'), '--check'],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_voc_pno_files_exist_but_are_not_in_pubspec(self):
        pub = (ROOT / 'pubspec.yaml').read_text('utf-8')
        for c in ('voc', 'pno'):
            self.assertTrue((ROOT / 'assets/l10n' / c / 'en.json').exists())
            self.assertNotIn(f'assets/l10n/{c}', pub)
        for c in ('gtr', 'ear'):
            self.assertRegex(pub, rf'- path: assets/l10n/{c}/\n\s+transformers:\n\s+- package: l10n_compact')

    def test_pending_counts_course_files(self):
        out = subprocess.run([sys.executable, str(ROOT / 'tool/build_message_ids.py'),
                              '--pending', 'content/v1'], capture_output=True, text=True, check=True).stdout
        d = json.loads(out)
        self.assertEqual(d['newIds'], {})
        self.assertTrue(all(v == [] or len(v) < 50 for v in d['missingTranslations'].values()),
                        {k: len(v) for k, v in d['missingTranslations'].items()})


if __name__ == '__main__':
    unittest.main()
