"""YENİ-43: unit tests of tool/count_practicable.py (python3 -B -m unittest tools/test_count_practicable.py)."""
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('count_practicable', ROOT / 'tool' / 'count_practicable.py')
cp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cp)

# Must equal the Dart predicate (test/practicable_count_test.dart).
# Singing and the piano have their own screens and their own comparison: no lesson
# of theirs counts here.
EXPECTED = {'gtr': 110, 'ear': 14, 'voc': 0, 'pno': 0}


def lesson(id_, seq=None, m=('M',), steps=('A2', 'A3'), clap=None):
    p = {'measurement': list(m), 'engineSteps': list(steps)}
    if seq is not None:
        p['sequence'] = seq
    if clap is not None:
        p['clap'] = clap
    return {'id': id_, 'practice': p}


class ParseTest(unittest.TestCase):
    def test_kinds(self):
        self.assertEqual(cp.parse_score('E2 F2 | G2'), ['pitch'] * 3)
        self.assertEqual(cp.parse_score('4/4: q q ee q | h h'), ['onset'] * 7)
        self.assertEqual(cp.parse_score('1 2 3'), ['degree'] * 3)

    def test_tie_merges_onsets(self):
        self.assertEqual(cp.parse_score('4/4: q~ q h'), ['onset', 'onset'])

    def test_chord_labels_and_power_chords(self):
        self.assertEqual(cp.parse_score('Am h hr'), ['onset'])
        self.assertEqual(cp.parse_score('E5 ee ee', power_chord_labels=True), ['onset'] * 4)
        self.assertEqual(cp.parse_score('E5 q', power_chord_labels=False), ['pitch', 'onset'])

    def test_errors(self):
        for bad in ('', '   ', 'zz', '7/16: q', '4/4: |', 'E2:z'):
            with self.assertRaises(cp.ScoreError, msg=bad):
                cp.parse_score(bad)


class PredicateTest(unittest.TestCase):
    def test_gtr_pitch_line(self):
        self.assertTrue(cp.is_practicable(lesson('gtr-a', 'E2 F2 G2')))

    def test_gtr_needs_microphone(self):
        self.assertFalse(cp.is_practicable(lesson('gtr-a', 'E2 F2', m=('D',), steps=('A0',))))

    def test_gtr_technique_and_chord_engine_excluded(self):
        self.assertFalse(cp.is_practicable(lesson('gtr-a', 'E2 h F2')))
        self.assertFalse(cp.is_practicable(lesson('gtr-a', 'E2 F2', steps=('A4',))))

    def test_gtr_rhythm_only_needs_a3(self):
        self.assertTrue(cp.is_practicable(lesson('gtr-a', '4/4: q q h', steps=('A3',))))
        self.assertFalse(cp.is_practicable(lesson('gtr-a', '4/4: q q h', steps=('A2',))))

    def test_no_sequence_no_clap(self):
        self.assertFalse(cp.is_practicable(lesson('gtr-a')))

    def test_ear_clap_block_and_rhythm_line(self):
        self.assertTrue(cp.is_practicable(lesson('ear-a', m=('M!',), steps=('A3',), clap={'lines': 1})))
        self.assertTrue(cp.is_practicable(lesson('ear-a', '4/4: q q q q', steps=('A3',))))
        self.assertFalse(cp.is_practicable(lesson('ear-a', 'C4 D4', steps=('A3',))))
        self.assertFalse(cp.is_practicable(lesson('ear-a', '4/4: q q q q', steps=('A2',))))

    def test_other_course_never(self):
        self.assertFalse(cp.is_practicable(lesson('voc-a', 'C4 D4')))


class RepoCountTest(unittest.TestCase):
    def test_counts_match_dart_pin(self):
        r = cp.measure(ROOT)
        self.assertEqual({k: c['practicable'] for k, c in r['courses'].items()}, EXPECTED)
        self.assertEqual(r['total']['practicable'], sum(EXPECTED.values()))
        # YENİ-11: file counts come from the generated lesson_counts.v1.json
        # (tool/lesson_tool.py sync), not from literals.
        import json
        gen = json.loads((ROOT / 'content' / 'meta' / 'lesson_counts.v1.json').read_text('utf-8'))['courses']
        for course in ('gtr', 'ear', 'voc', 'pno'):
            self.assertEqual(r['courses'][course]['files'], gen[course]['lessons'] + gen[course]['tests'])


if __name__ == '__main__':
    unittest.main()
