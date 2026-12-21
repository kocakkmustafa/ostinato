"""YENİ-43: the "practicable lesson" count (lessons the measured practice loop can run).

  python3 tool/count_practicable.py            # human line per course + total
  python3 tool/count_practicable.py --json     # the same, machine readable
  python3 tool/count_practicable.py --ids      # the practicable lesson ids (JSON list)
  python3 tool/count_lessons.py --practicable  # the lesson count and this one together

"Practicable" = `V1PracticeCatalog.isPracticable` in
lib/app/practice/loop/v1_practice_catalog.dart: a microphone-measured lesson
(`M`/`M!`) whose written line the practice screen can judge. This file is a
line-by-line port of that predicate and of `PracticeScore.parse`
(lib/app/practice/loop/practice_score.dart); if either Dart file changes, change
this port too. test/practicable_count_test.dart (Dart) pins the same numbers
against the real Dart predicate, so a drift fails there.

Like the Dart catalog (it loads every `content/v1/gtr/*.json`), level tests are
inside the count; the lessons-only figure is given next to it. Only shipped
courses (pubspec assets) are counted, as in count_lessons.py.
"""
from __future__ import annotations

import importlib.util
import json
import math
import re
import sys
from pathlib import Path

APP = Path(__file__).resolve().parents[1]
A = re.ASCII
TEST_FILE = re.compile(r'-test(-[ab])?\.json$')


class ScoreError(ValueError):
    """Dart FormatException of PracticeScore.parse."""


_METER = re.compile(r'^\s*(\d{1,2})/(\d{1,2})\s*:\s*', A)
_PITCH = re.compile(r'([A-G])([#b♯♭]?)(-?\d)(?::([whqets~.r]+))?', A)
_RHYTHM = re.compile(r'(?:[whqets]\.?)(?:~[whqets]\.?)*r?', A)
_DEGREE = re.compile(r"([b#♭♯]?)(\d+)([',]*)(?::([whqets~.]+))?", A)
_DEGREES = re.compile(
    r"[b#♭♯]?\d+[',]*(?::[whqets~.]+)?(?:-[b#♭♯]?\d+[',]*(?::[whqets~.]+)?)*", A)
_REPEAT = re.compile(r'[×x](\d{1,2})', A)
_CHORD_LABEL = re.compile(
    r'[A-G][#b♯♭]?(?:m|maj7|m7|7|sus2|sus4|add9|dim|aug)?(?:/[A-G][#b♯♭]?)?', A)
_POWER_CHORD = re.compile(r'[A-G][#b♯♭]?5', A)
_BASE = {'w': 4.0, 'h': 2.0, 'q': 1.0, 'e': .5, 't': 1 / 3, 's': .25}
_STEPS = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}


def _duration(token: str) -> float:
    total = 0.0
    for part in token.split('~'):
        if not part:
            raise ScoreError(f'Bad tie in {token}')
        if part[0] not in _BASE:
            raise ScoreError(f'Bad duration {token}')
        if len(part) == 1:
            total += _BASE[part[0]]
        elif part == part[0] + '.':
            total += _BASE[part[0]] * 1.5
        else:
            raise ScoreError(f'Bad duration {token}')
    return total


def _strip_tie(token: str) -> str:
    return re.sub(r'~$', '', token, count=1)


def _is_rhythm_token(token: str) -> bool:
    return token == 'ee' or bool(_RHYTHM.fullmatch(_strip_tie(token)))


def parse_score(sequence: str, power_chord_labels: bool = False) -> list[str]:
    """Event kinds ('pitch' | 'onset' | 'degree') of a written line, or ScoreError."""
    text = sequence.strip()
    if not text:
        raise ScoreError('Empty sequence')
    beats_per_bar = 4
    meter = _METER.match(text)
    if meter:
        top, bottom = int(meter[1]), int(meter[2])
        if top < 1 or top > 12 or bottom not in (2, 4, 8):
            raise ScoreError('Unsupported meter')
        quarters = top * 4 / bottom
        if quarters != round(quarters):
            raise ScoreError('Meter must fill whole beats')
        beats_per_bar = round(quarters)
        text = text[meter.end():]

    raw: list[list] = []  # [kind, start, duration]
    position = 0.0
    tie_in = False
    for segment in text.split('|'):
        tokens = [t for t in re.split(r'\s+', segment.strip(), flags=A) if t]
        if not tokens:
            continue
        position = math.ceil(position / beats_per_bar) * float(beats_per_bar)
        for t, token in enumerate(tokens):
            if _CHORD_LABEL.fullmatch(token):
                continue
            if (power_chord_labels and _POWER_CHORD.fullmatch(token)
                    and t + 1 < len(tokens) and _is_rhythm_token(tokens[t + 1])):
                continue
            repeat = _REPEAT.fullmatch(token)
            if repeat:
                if int(repeat[1]) < 1:
                    raise ScoreError('Bad repeat')
                continue
            pitch = _PITCH.fullmatch(token)
            if pitch:
                dur = 1.0 if pitch[4] is None else _duration(pitch[4])
                shift = {'#': 1, '♯': 1, 'b': -1, '♭': -1}.get(pitch[2], 0)
                midi = (int(pitch[3]) + 1) * 12 + _STEPS[pitch[1]] + shift
                if midi < 0 or midi > 127:
                    raise ScoreError('Pitch out of range')
                raw.append(['pitch', position, dur])
                position += dur
                tie_in = False
                continue
            tie_in = tie_in and bool(_RHYTHM.fullmatch(_strip_tie(token)))
            if _DEGREES.fullmatch(token):
                for d in token.split('-'):
                    m = _DEGREE.fullmatch(d)
                    dur = 1.0 if m[4] is None else _duration(m[4])
                    raw.append(['degree', position, dur])
                    position += dur
                continue
            if token == 'ee':
                for _ in range(2):
                    raw.append(['onset', position, .5])
                    position += .5
                continue
            tie_out = len(token) > 1 and token.endswith('~')
            body = token[:-1] if tie_out else token
            if _RHYTHM.fullmatch(body):
                rest = body.endswith('r')
                dur = _duration(body[:-1] if rest else body)
                if rest:
                    pass  # a rest ends any open tie
                elif tie_in and raw:
                    last = raw.pop()
                    raw.append([last[0], last[1], last[2] + dur])
                else:
                    raw.append(['onset', position, dur])
                position += dur
                tie_in = tie_out and not rest
                continue
            raise ScoreError(f'Unknown sequence token "{token}"')
    if not raw:
        raise ScoreError('No events')
    return [e[0] for e in raw]


TECHNIQUE = re.compile(r'(?:^|\s)(?:h|p|b|pb|r|vib|/)(?=\s|$)|[A-G][#b♯♭]?\d/[A-G]', A)
_RHYTHM_STEPS = {'A1', 'A2', 'A3'}


def _score_kinds(practice: dict, course: str) -> list[str] | None:
    seq = practice.get('sequence')
    if seq is None:
        # A clap block draws valid rhythm lines (A3 onsets only): always parses.
        return ['onset'] if practice.get('clap') is not None else None
    try:
        return parse_score(seq, power_chord_labels=course == 'gtr')
    except ScoreError:
        return None


def _rhythm_only(kinds: list[str] | None) -> bool:
    return bool(kinds) and all(k == 'onset' for k in kinds)


def is_practicable(lesson: dict) -> bool:
    """Port of V1PracticeCatalog.isPracticable (course = the id's first segment)."""
    practice = lesson.get('practice') or {}
    course = str(lesson.get('id', '')).split('-')[0]
    if practice.get('sequence') is None and practice.get('clap') is None:
        return False
    kinds = _score_kinds(practice, course)
    measurement = practice.get('measurement', [])
    steps = practice.get('engineSteps', [])
    mic = 'M' in measurement or 'M!' in measurement
    if course == 'ear':  # clapping lessons only
        if practice.get('clap') is not None:
            return True
        if not mic or not steps or any(s != 'A3' for s in steps):
            return False
        return _rhythm_only(kinds)
    if course != 'gtr' or not mic:
        return False
    if 'A4' in steps:  # chord engine, not a single-note judge
        return False
    if kinds is None:
        return False
    if 'pitch' in kinds:
        return not TECHNIQUE.search(practice['sequence'])
    return _rhythm_only(kinds) and 'A3' in steps and all(s in _RHYTHM_STEPS for s in steps)


def _load_counter():
    spec = importlib.util.spec_from_file_location(
        'count_lessons_yeni43', Path(__file__).with_name('count_lessons.py'))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def measure(app: Path = APP) -> dict:
    counter = _load_counter()
    courses = counter.shipped_courses((app / 'pubspec.yaml').read_text('utf-8'))
    out: dict[str, dict[str, int]] = {}
    for course in courses:
        files = tests = prac = prac_tests = 0
        for path in sorted((app / 'content' / 'v1' / course).glob('*.json')):
            data = json.loads(path.read_text('utf-8'))
            files += 1
            is_test = bool(TEST_FILE.search(path.name))
            tests += is_test
            if is_practicable(data):
                prac += 1
                prac_tests += is_test
        out[course] = {'files': files, 'lessons': files - tests, 'tests': tests,
                       'practicable': prac, 'practicableLessons': prac - prac_tests,
                       'practicableTests': prac_tests}
    keys = next(iter(out.values()), {})
    return {'courses': out,
            'total': {k: sum(c[k] for c in out.values()) for k in keys},
            'sourceCommit': counter.source_commit()}


def practicable_ids(app: Path = APP) -> list[str]:
    """Sorted ids of every practicable file of the shipped courses (O2-092: the
    per-lesson cross-check against the Dart predicate, test/content_truth_guard_test.dart)."""
    counter = _load_counter()
    out: list[str] = []
    for course in counter.shipped_courses((app / 'pubspec.yaml').read_text('utf-8')):
        for path in sorted((app / 'content' / 'v1' / course).glob('*.json')):
            data = json.loads(path.read_text('utf-8'))
            if is_practicable(data):
                out.append(data['id'])
    return sorted(out)


def format_human(result: dict) -> list[str]:
    lines = []
    for course, c in result['courses'].items():
        lines.append(
            f"{course}: {c['practicable']}/{c['files']} pratik edilebilir "
            f"({c['practicableLessons']}/{c['lessons']} ders + "
            f"{c['practicableTests']}/{c['tests']} test)")
    t = result['total']
    lines.append(
        f"toplam: {t['practicable']}/{t['files']} pratik edilebilir · SHA {result['sourceCommit']}")
    return lines


def main(argv: list[str]) -> int:
    if '--ids' in argv:
        json.dump(practicable_ids(), sys.stdout)
        sys.stdout.write('\n')
        return 0
    result = measure()
    if '--json' in argv:
        json.dump(result, sys.stdout, ensure_ascii=False, indent=2)
        sys.stdout.write('\n')
    else:
        print('\n'.join(format_human(result)))
    return 0 if result['courses'] else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
