"""YENİ-11: tool/lesson_tool.py — one command adds a lesson and every derived number follows."""
import json
import re
import shutil
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import lesson_tool as lt  # noqa: E402

APP = Path(__file__).resolve().parents[1]

SPEC = dict(
    id='gtr-s1-m02-13', title_en='Caring for the guitar', title_tr='Gitarın bakımı',
    goal_en='Puts the care steps in order.', goal_tr='Bakım adımlarını sıraya koyar.',
    task_en='Put 5 care steps in order.', task_tr='5 bakım adımını sıraya koy.',
    measure='D', steps='A0', refs='—', drill_type='ordering', drill_count=5,
    drill_params={'set': 'guitar_care'}, minutes=5,
    explanation=[
        {'en': 'Wipe the strings after playing.', 'tr': 'Çaldıktan sonra telleri sil.'},
        {'en': 'A dry cloth keeps sweat off the strings.', 'tr': 'Kuru bir bez teri tellerden uzak tutar.'},
        {'en': 'Store the guitar in its case or on a stand.', 'tr': 'Gitarı kılıfında ya da askıda sakla.'},
    ],
    common_errors=[{'error': {'en': 'Different order: tuning before wiping.', 'tr': 'Farklı sıra: silmeden önce akort.'}, 'fix': {'en': 'Wipe first, then tune.', 'tr': 'Önce sil, sonra akort et.'}}],
    adaptation={'en': 'Do two steps at a time.', 'tr': 'Adımları ikişer ikişer yap.'},
)


def sandbox() -> Path:
    root = Path(tempfile.mkdtemp(prefix='lesson-tool-'))
    shutil.copytree(APP / 'docs' / 'v1-curriculum', root / 'docs' / 'v1-curriculum')
    shutil.copytree(APP / 'content' / 'v1', root / 'content' / 'v1')
    shutil.copytree(APP / 'content' / 'meta', root / 'content' / 'meta')
    shutil.copy(APP / 'pubspec.yaml', root / 'pubspec.yaml')
    shutil.copytree(APP / 'docs' / 'store', root / 'docs' / 'store', ignore=shutil.ignore_patterns('*.md', 'feature-graphics', 'icon-candidates', 'screenshots'))
    (root / 'lib' / 'app').mkdir(parents=True)
    shutil.copy(APP / 'lib' / 'app' / 'course_access.dart', root / 'lib' / 'app' / 'course_access.dart')
    shutil.copy(APP / 'lib' / 'app' / 'ostinato_release_policy.dart', root / 'lib' / 'app' / 'ostinato_release_policy.dart')
    (root / 'lib' / 'app' / 'curriculum').mkdir()
    shutil.copy(APP / 'lib' / 'app' / 'curriculum' / 'v1_lesson.dart', root / 'lib' / 'app' / 'curriculum' / 'v1_lesson.dart')
    return root


class LessonToolTest(unittest.TestCase):
    def setUp(self) -> None:
        self.root = sandbox()
        self.addCleanup(shutil.rmtree, self.root, True)

    def test_repo_is_consistent_before_adding(self) -> None:
        self.assertEqual(lt.check(self.root), [])

    def test_add_writes_lesson_row_headings_and_derived_counts(self) -> None:
        # Numbers are relative to the tree copied into the sandbox, so adding the
        # example lesson to the real repo never breaks this test.
        before = lt.expected_counts(self.root)['courses']['gtr']
        pin_before = json.loads((self.root / 'docs/v1-curriculum/counts.v1.json').read_text('utf-8'))
        plan0 = (self.root / 'docs/v1-curriculum/10-gitar.md').read_text('utf-8')
        s1_before = int(re.search(r'## S1 — Temel \((\d+)\)', plan0).group(1))
        m02_before = int(re.search(r'### M02 .*\((\d+)\)', plan0).group(1))
        lt.add_lesson(self.root, SPEC)
        body = json.loads((self.root / 'content/v1/gtr/gtr-s1-m02-13.json').read_text('utf-8'))
        self.assertEqual(body['title'], {'en': 'Caring for the guitar', 'tr': 'Gitarın bakımı'})
        self.assertEqual(body['practice']['drill']['type'], 'ordering')
        self.assertEqual(body['fallback'], 'noEngine')
        plan = (self.root / 'docs/v1-curriculum/10-gitar.md').read_text('utf-8')
        self.assertIn('| gtr-s1-m02-13 | Caring for the guitar / Gitarın bakımı |', plan)
        self.assertRegex(plan, rf'## S1 — Temel \({s1_before + 1}\)')
        m02 = next(l for l in plan.splitlines() if l.startswith('### M02 '))
        self.assertTrue(m02.endswith(f'({m02_before + 1})'), m02)
        lt.sync(self.root, manifest=False, message_ids=False)
        pin = json.loads((self.root / 'docs/v1-curriculum/counts.v1.json').read_text('utf-8'))
        self.assertEqual(pin['lessons']['gtr'], pin_before['lessons']['gtr'] + 1)
        exp = json.loads((self.root / 'content/meta/lesson_counts.v1.json').read_text('utf-8'))
        self.assertEqual(exp['courses']['gtr'], {'lessons': before['lessons'] + 1, 'tests': before['tests']})
        doc = (self.root / 'docs/v1-curriculum/70-motor-bagimliligi.md').read_text('utf-8')
        self.assertTrue(doc.startswith(f"# Motor bağımlılık özeti (v1, {pin_before['lessons']['total'] + 1} ders)"))
        self.assertEqual(lt.check(self.root), [])
        # the 14 store listings follow the new counts (OST-209 gate stays strict)
        store = self.root / 'docs' / 'store'
        self.assertEqual(len(list(store.glob('listing*.json'))), 14)
        # the total of every open course; `before` pins that guitar really grew by one
        others = sum(c['lessons'] for k, c in lt.expected_counts(self.root)['courses'].items() if k != 'gtr')
        self.assertIn(f"{before['lessons'] + 1 + others} lessons", (store / 'listing.json').read_text('utf-8'))

    def test_sync_files_lesson_text_into_course_files_and_check_flags_stale(self) -> None:
        calls: list[list[str]] = []
        real = lt._run
        lt._run = lambda root, cmd: calls.append(cmd) or '{"newIds": {}}'
        try:
            lt.sync(self.root, manifest=False, message_ids=True)
            lt.check(self.root, message_ids=True)
        finally:
            lt._run = real
        split = ['python3', 'tool/split_l10n_courses.py']
        self.assertIn(split, calls)
        self.assertIn(split + ['--check'], calls)
        self.assertLess(calls.index(['python3', 'tool/build_message_ids.py', '--add', 'content/v1']),
                        calls.index(split))

    def test_sync_rewrites_pl_noun_form_with_the_number(self) -> None:
        pl = self.root / 'docs' / 'store' / 'listing.pl.json'
        d = json.loads(pl.read_text('utf-8'))
        d['appStore']['promotionalText'] = re.sub(r'(\d+) lekcj\w+', r'\1 lekcje', d['appStore']['promotionalText'])
        pl.write_text(json.dumps(d, ensure_ascii=False, indent=2) + '\n', 'utf-8')
        texts = lt.store_listing_texts(self.root)
        out = json.loads(texts[pl])
        for field in (out['appStore']['promotionalText'], out['playStore']['shortDescription']):
            m = re.search(r'(\d+) lekcj(\w+)', field)
            n = int(m[1])
            want = 'lekcja' if n == 1 else ('lekcje' if n % 10 in (2, 3, 4) and n % 100 not in (12, 13, 14) else 'lekcji')
            self.assertEqual('lekcj' + m[2], want, field)

    def test_store_texts_check_each_listing_under_its_language_code(self) -> None:
        # #373 artığı: denetçiye dosya adı ('listing.pl.json') değil dil kodu ('pl') gitmeli,
        # yoksa pl çoğul denetimi sync içinde atlanır.
        seen = []
        real = lt._store

        def spy():
            mod = real()
            orig = mod.check_listing
            mod.check_listing = lambda listing, measured, lang: seen.append(lang) or orig(listing, measured, lang)
            return mod

        lt._store = spy
        try:
            lt.store_listing_texts(self.root)
        finally:
            lt._store = real
        self.assertIn('pl', seen)
        self.assertIn('en', seen)
        self.assertFalse([x for x in seen if x.startswith('listing')], seen)

    def test_check_flags_stale_derived_files(self) -> None:
        lt.add_lesson(self.root, SPEC)  # no sync
        problems = '\n'.join(lt.check(self.root))
        self.assertIn('counts.v1.json', problems)
        self.assertIn('lesson_counts.v1.json', problems)
        self.assertIn('70-motor', problems)

    def test_add_refuses_duplicate_and_bad_id(self) -> None:
        with self.assertRaises(lt.ToolError):
            lt.add_lesson(self.root, {**SPEC, 'id': 'gtr-s1-m02-10'})
        with self.assertRaises(lt.ToolError):
            lt.add_lesson(self.root, {**SPEC, 'id': 'gtr-s1-m02-14'})  # gap in module

    def test_add_refuses_banned_word(self) -> None:
        with self.assertRaises(lt.ToolError):
            lt.add_lesson(self.root, {**SPEC, 'task_en': 'Mark the wrong step.'})

    def test_evidence_is_bound_to_sha_and_covers_six_proofs(self) -> None:
        lt.add_lesson(self.root, SPEC)
        lt.sync(self.root, manifest=False, message_ids=False)
        ev = lt.evidence(self.root, 'gtr-s1-m02-13', sha='a' * 40)
        self.assertEqual(ev['sha'], 'a' * 40)
        self.assertEqual(set(ev['proofs']), {'count', 'access', 'practice', 'entitlement', 'label', 'language'})
        self.assertEqual(ev['proofs']['entitlement']['free'], True)  # S1 is free
        self.assertEqual(ev['proofs']['access']['availability'], 'open')
        self.assertEqual(ev['proofs']['practice']['drill'], 'ordering')
        self.assertEqual(ev['proofs']['language']['locales'], ['en', 'tr'])
        self.assertTrue(ev['ok'])
        self.assertTrue(all(p['ok'] for p in ev['proofs'].values()))

    def test_evidence_fails_when_any_proof_fails(self) -> None:
        lt.add_lesson(self.root, {**SPEC, 'drill_type': 'not_a_drill'})
        lt.sync(self.root, manifest=False, message_ids=False)
        ev = lt.evidence(self.root, 'gtr-s1-m02-13', sha='b' * 40)
        self.assertFalse(ev['proofs']['practice']['ok'])
        self.assertFalse(ev['ok'])
        # entitlement: a course the free-scope map does not know is a failed proof
        (self.root / 'lib/app/course_access.dart').write_text(
            (self.root / 'lib/app/course_access.dart').read_text('utf-8').replace("'gtr': {'s1'},", ''), 'utf-8')
        self.assertFalse(lt.evidence(self.root, 'gtr-s1-m02-13', sha='b' * 40)['proofs']['entitlement']['ok'])

    def test_a_course_behind_a_switch_is_free_only_when_it_is_on(self) -> None:
        policy = self.root / 'lib/app/ostinato_release_policy.dart'
        today = policy.read_text('utf-8')
        for constant, course in (('ostinatoVoiceAvailable', 'voc'), ('ostinatoPianoAvailable', 'pno')):
            for value in ('false', 'true'):
                text, n = re.subn(rf'const bool {constant} = \w+;', f'const bool {constant} = {value};', today)
                self.assertEqual(n, 1)
                policy.write_text(text, 'utf-8')
                free = lt._free_stages(self.root)
                self.assertEqual(free.get(course), ['s1'] if value == 'true' else None)
                self.assertEqual(free['gtr'], ['s1'])

    def test_cli_help_runs(self) -> None:
        r = subprocess.run([sys.executable, str(APP / 'tool' / 'lesson_tool.py'), '--help'],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0)


class TurkishSuffixTests(unittest.TestCase):
    """YENİ-56: 3rd-person possessive suffix after a numeral follows how the number is read."""

    def test_tr_poss_numbers(self) -> None:
        want = {1: "1'i", 2: "2'si", 3: "3'ü", 4: "4'ü", 5: "5'i", 6: "6'sı", 7: "7'si", 8: "8'i", 9: "9'u",
                10: "10'u", 20: "20'si", 30: "30'u", 40: "40'ı", 50: "50'si", 60: "60'ı", 70: "70'i",
                80: "80'i", 90: "90'ı", 100: "100'ü", 13: "13'ü", 27: "27'si", 11: "11'i", 38: "38'i"}
        for n, text in want.items():
            self.assertEqual(lt.tr_poss(n), text, n)

    def test_drill_pass_text_uses_suffix(self) -> None:
        for count, need, tail in ((8, 7, "7'si"), (5, 4, "4'ü"), (12, 6, "6'sı"), (10, 9, "9'u")):
            spec = dict(SPEC, drill_count=count, min_correct=need)
            row = types.SimpleNamespace(id=SPEC['id'], measure=['D'], steps=['A0'], refs=['—'], course='gtr', gate='')
            tr = lt._lesson_body(spec, row)['practice']['pass']['text']['tr']
            self.assertIn(f'en az {tail} doğru', tr)



if __name__ == '__main__':
    unittest.main()
