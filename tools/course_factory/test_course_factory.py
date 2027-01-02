"""Tests of the course factory on small made-up drafts, one per draft format.

  python3 -B -m unittest discover -s tools/course_factory -p 'test_*.py'
"""
from __future__ import annotations

import contextlib
import copy
import io
import json
import shutil
import tempfile
import unittest
from pathlib import Path

import convert
import lesson_shape as shape
import readers

NA = 'NOT APPROVED'


def text(word: str) -> dict:
    return {'en': word, 'tr': word + ' tr'}


def ukulele(stage, test):
    return {'id': f'uke-s{stage}-{2 if test else 1:02d}', 'kind': 'test' if test else 'lesson',
            'stage': stage, 'programme': {'week': 1, 'day': 1, 'sessionsPerWeek': 5},
            'title': text('t'), 'goal': text('g'), 'text': text('x'),
            'play': [{'type': 'pick'}], 'tempo': {'start': 55, 'target': 75},
            'pass': {'type': 'test' if test else 'notes', 'text': text('p')},
            'minutes': 10, 'approval': NA}


def bass(stage, test):
    name = f'bass-stage-{stage}'
    if test:
        return {'id': f'bass-s{stage}-test', 'title': text('t'), 'goal': text('g'),
                'pass': text('p'), 'programme': {'name': name, 'day': 31},
                'parts': [{'title': text('a'), 'play': {'bars': []},
                           'tempo': {'start': 70, 'target': 70},
                           'pass': {'by': 'sound', 'text': text('p')}}]}
    return {'id': f'bass-s{stage}-m01-01', 'module': text('m'), 'title': text('t'),
            'goal': text('g'), 'how': text('h'), 'play': {'bars': [['E0w']]},
            'tempo': {'start': 60, 'target': 80}, 'pass': {'by': 'sound', 'text': text('p')},
            'programme': {'name': name, 'day': 1}}


def violin(stage, test):
    return {'id': f'vln-s{stage}-test' if test else f'vln-s{stage}-01',
            'kind': 'test' if test else 'lesson', 'stage': stage, 'order': 2 if test else 1,
            'skill': 's', 'programme': {'week': 1, 'session': 1, 'block': 'piece'},
            'title': text('t'), 'goal': text('g'), 'tip': text('x'), 'play': 'D4:w',
            'meter': '4/4', 'bpm': 60, 'beat': 'q', 'position': 1, 'stroke': 'bow',
            'pass': {'by': 'self', 'text': text('p')}, 'status': NA}


def flute(stage, test):
    entry = {'id': f'flt-s{stage}-test' if test else f'flt-s{stage}-01',
             'day': {'week': 1, 'session': 1}, 'meter': '4/4', 'tempo': [60, 72], 'by': 'app',
             'new': [], 'play': 'C5:4', 'en': {'title': 't', 'goal': 'g', 'text': 'x'},
             'tr': {'title': 't', 'goal': 'g', 'text': 'x'}}
    if test:
        entry['type'] = 'test'
    return entry


def rhythm(stage, test):
    return {'id': f'rhy-s{stage}-test' if test else f'rhy-s{stage}-01',
            'kind': 'test' if test else 'lesson', 'approval': NA, 'title': text('t'),
            'goal': text('g'), 'how': text('h'), 'input': 'tap',
            'play': [{'rhythm': '4/4: q q q q'}], 'tempo': {'open': 65, 'target': 80},
            'pass': {'mode': 'timing', 'level': 1, 'text': text('p')},
            'programme': {'week': 1, 'session': 1}, 'minutes': 8}


def reading(stage, test):
    return {'id': f'rt-s{stage}-test' if test else f'rt-s{stage}-01',
            'kind': 'test' if test else 'lesson', 'stage': stage, 'status': NA,
            'programme': {'week': 1, 'session': 1, 'minutes': 12}, 'title': text('t'),
            'goal': text('g'), 'text': text('x'), 'play': {'clef': 'treble'}, 'tempo': 70,
            'questions': [{'prompt': text('q'), 'answer': '1', 'choices': ['1', '2']}],
            'pass': {'correct': 1, 'of': 1, 'rule': text('p')}}


def write_drafts(root: Path, change=None) -> None:
    """A folder per course, every stage with one lesson and one level test."""
    makers = {'ukulele': ukulele, 'bass': bass, 'violin': violin, 'flute': flute,
              'rhythm': rhythm, 'reading-theory': reading}
    files = {}
    for course, make in makers.items():
        for stage in shape.STAGES:
            pair = [make(stage, False), make(stage, True)]
            if course == 'ukulele':
                files[f'{course}/stage-{stage}.json'] = pair
            elif course == 'bass':
                files[f'{course}/stage-{stage}.json'] = {
                    'course': course, 'approval': NA,
                    'stage': {'number': stage, 'title': text('s')},
                    'lessons': pair[:1], 'test': pair[1]}
            elif course == 'violin':
                files[f'{course}/stage-{stage}.json'] = {
                    'course': course, 'stage': stage, 'title': text('s'), 'status': NA,
                    'programme': {'sessionsPerWeek': 4, 'minutesPerSession': '10-20'},
                    'lessons': pair}
            elif course == 'flute':
                files[f'{course}/stage{stage}.json'] = {'stage': stage, 'lessons': pair}
            elif course == 'rhythm':
                files[f'{course}/stage-{stage}.json'] = {
                    'format': 'rhythm-draft-1', 'stage': stage, 'approval': NA,
                    'name': text('s'), 'sessionsPerWeek': 4, 'lessons': pair}
            else:
                files[f'{course}/stage-{stage}.json'] = {
                    'stage': stage, 'title': text('s'), 'lessons': pair}
    sentence = {str(s): text('pass') for s in shape.STAGES}
    files['flute/course.json'] = {
        'approval': NA, 'programme': {'sessionsPerWeek': 4, 'minutes': [10, 20]},
        'passRule': {'minHeard': 0.8, 'minCorrect': {str(s): 0.8 for s in shape.STAGES},
                     'tempo': {'app': 'start', 'test': 'target'}},
        'passText': {'app': sentence, 'test': sentence, 'self': text('self')}}
    files['reading-theory/course.json'] = {
        'status': NA, 'programme': {'sessionsPerWeek': 4, 'minutes': [10, 20]},
        'labels': {'M3': text('major third')}}
    if change:
        change(files)
    for name, body in files.items():
        (root / name).parent.mkdir(parents=True, exist_ok=True)
        (root / name).write_text(json.dumps(body), encoding='utf-8')


class Factory(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.drafts = self.root / 'drafts'
        self.out = self.root / 'out'

    def run_tool(self, change=None) -> tuple[int, str]:
        shutil.rmtree(self.drafts, ignore_errors=True)
        write_drafts(self.drafts, change)
        with contextlib.redirect_stdout(io.StringIO()) as said:
            code = convert.main(['--drafts', str(self.drafts), '--out', str(self.out)])
        return code, said.getvalue()

    def lesson(self, course, ident):
        return json.loads((self.out / course / f'{ident}.json').read_text(encoding='utf-8'))

    def test_all_six_formats_become_one_shape(self):
        code, said = self.run_tool()
        self.assertEqual(code, 0, said)
        for course in readers.COURSES:
            files = list((self.out / course).glob('*-s*.json'))
            self.assertEqual(len(files), 10, course)
            for file in files:
                lesson = json.loads(file.read_text(encoding='utf-8'))
                self.assertEqual(sorted(lesson), sorted(shape.KEYS))
                self.assertEqual(shape.lint_lesson(lesson), [])

    def test_programme_and_pass_rules_are_carried(self):
        self.run_tool()
        flute_lesson = self.lesson('flute', 'flt-s2-01')
        self.assertEqual(flute_lesson['programme']['sessionMinutes'], [10, 20])
        self.assertEqual(flute_lesson['practice']['pass']['text'], text('pass'))
        bass_lesson = self.lesson('bass', 'bass-s1-m01-01')
        self.assertEqual(bass_lesson['programme']['day'], 1)
        self.assertIsNone(bass_lesson['programme']['sessionsPerWeek'])
        self.assertEqual(self.lesson('bass', 'bass-s1-test')['practice']['pass']['by'], 'parts')
        self.assertEqual(self.lesson('rhythm', 'rhy-s1-01')['practice']['input'], 'screen')

    def test_sentences_are_listed_as_not_approved(self):
        self.run_tool()
        listed = (self.out / 'SENTENCES.md').read_text(encoding='utf-8')
        self.assertIn(NA, listed)
        self.assertIn('| major third |', listed)
        self.assertEqual(listed.count('| rt-s0-01 | q | q tr |'), 1)

    def test_a_lesson_that_cannot_be_read_is_named_with_the_reason(self):
        def change(files):
            files['ukulele/stage-2.json'][0]['surprise'] = 1
            del files['violin/stage-3.json']['lessons'][0]['tip']
            files['flute/stage1.json']['lessons'][0]['tempo'] = []

        code, said = self.run_tool(change)
        self.assertEqual(code, 1)
        self.assertIn('uke-s2-01: draft has unknown keys: surprise', said)
        self.assertIn('vln-s3-01: draft lacks tip', said)
        self.assertIn('flt-s1-01: unexpected shape (IndexError', said)

    def test_the_practice_block_is_carried(self):
        self.run_tool()
        self.assertEqual(self.lesson('violin', 'vln-s1-01')['programme']['block'], 'piece')
        self.assertIsNone(self.lesson('flute', 'flt-s1-01')['programme']['block'])

    def test_an_unknown_field_inside_an_entry_is_named(self):
        places = {
            'ukulele/stage-1.json': [('programme',), ('tempo',), ('pass',)],
            'bass/stage-1.json': [('lessons', 0, 'programme'), ('lessons', 0, 'tempo'),
                                  ('lessons', 0, 'pass'), ('test', 'parts', 0),
                                  ('test', 'parts', 0, 'tempo'), ('test', 'parts', 0, 'pass')],
            'violin/stage-1.json': [('lessons', 0, 'programme'), ('lessons', 0, 'pass')],
            'flute/stage1.json': [('lessons', 0, 'day'), ('lessons', 0, 'en')],
            'rhythm/stage-1.json': [('lessons', 0, 'programme'), ('lessons', 0, 'tempo'),
                                    ('lessons', 0, 'pass')],
            'reading-theory/stage-1.json': [('lessons', 0, 'programme'), ('lessons', 0, 'pass')],
        }
        for name, paths in places.items():
            for path in paths:
                if name.startswith('ukulele'):
                    path = (0,) + path

                def change(files, name=name, path=path):
                    node = files[name]
                    for step in path:
                        node = node[step]
                    node['surprise'] = 1

                with self.subTest(file=name, path=path):
                    code, said = self.run_tool(change)
                    self.assertEqual(code, 1)
                    self.assertIn('surprise', said)

    def test_an_unknown_field_of_a_draft_file_stops_the_course(self):
        for name in ('bass/stage-1.json', 'violin/stage-1.json', 'flute/stage1.json',
                     'flute/course.json', 'rhythm/stage-1.json',
                     'reading-theory/stage-1.json', 'reading-theory/course.json'):
            def change(files, name=name):
                files[name]['surprise'] = 1

            with self.subTest(file=name):
                code, said = self.run_tool(change)
                self.assertEqual(code, 1)
                self.assertIn('surprise', said)

    def test_a_draft_file_that_is_not_read_is_named(self):
        def change(files):
            files['ukulele/stage-5.json'] = []

        code, said = self.run_tool(change)
        self.assertEqual(code, 1)
        self.assertIn('ukulele: stage-5.json is not read', said)

    def test_a_missing_stage_file_is_named(self):
        def change(files):
            del files['rhythm/stage-4.json']

        code, said = self.run_tool(change)
        self.assertEqual(code, 1)
        self.assertIn('rhythm: reading stopped: stage-4.json: file is missing', said)

    def test_lint_faults_are_reported(self):
        def change(files):
            files['ukulele/stage-1.json'][0]['title']['tr'] = ' '
            files['rhythm/stage-1.json']['lessons'][0]['tempo'] = {'open': 90, 'target': 80}
            files['violin/stage-1.json']['lessons'].pop()
            files['bass/stage-1.json']['test']['parts'][0]['pass']['text'] = {'en': 'p'}

        code, said = self.run_tool(change)
        self.assertEqual(code, 1)
        for expected in ('uke-s1-01: title needs en and tr', 'rhy-s1-01: tempo 90 to 80',
                         'violin: stage 1: 0 level tests',
                         'bass-s1-test: part 1: pass text needs en and tr'):
            self.assertIn(expected, said)

    def test_a_repeated_id_does_not_overwrite_the_first(self):
        def change(files):
            files['ukulele/stage-1.json'][1] = copy.deepcopy(files['ukulele/stage-1.json'][0])

        code, said = self.run_tool(change)
        self.assertEqual(code, 1)
        self.assertIn('uke-s1-01: id used twice', said)
        self.assertEqual(self.lesson('ukulele', 'uke-s1-01')['order'], 1)

    def test_a_foreign_folder_is_not_emptied(self):
        self.out.mkdir()
        (self.out / 'keep.txt').write_text('x', encoding='utf-8')
        with self.assertRaises(SystemExit):
            self.run_tool()
        self.assertTrue((self.out / 'keep.txt').exists())

    def test_a_second_run_replaces_the_first(self):
        self.run_tool()
        (self.out / 'ukulele' / 'stale.json').write_text('{}', encoding='utf-8')
        code, said = self.run_tool()
        self.assertEqual(code, 0, said)
        self.assertFalse((self.out / 'ukulele' / 'stale.json').exists())


if __name__ == '__main__':
    unittest.main()
