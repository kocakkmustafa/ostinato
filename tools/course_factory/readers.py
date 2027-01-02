"""Readers of the six draft formats (`docs/course-drafts/<course>/`).

Each reader yields `(file name, stage, order, draft entry, context)`; the
converter of the same course turns one entry into the lesson shape. A fault in
one entry raises `DraftError`, so it is named and the others are still read.
The written notes are carried over unchanged under `practice.play`.
"""
from __future__ import annotations

import json
from pathlib import Path

from lesson_shape import APPROVAL, PROGRAMME_KEYS, SCHEMA, STAGES


class DraftError(ValueError):
    pass


def _load(path: Path):
    if not path.is_file():
        raise DraftError(f'{path.name}: file is missing')
    try:
        return json.loads(path.read_text(encoding='utf-8'))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise DraftError(f'{path.name}: not readable JSON ({error})') from error


def _need(entry: dict, *keys: str) -> None:
    missing = [k for k in keys if k not in entry]
    if missing:
        raise DraftError(f'draft lacks {", ".join(missing)}')


def _only(entry: dict, allowed: set[str]) -> None:
    """A key the reader does not know would be lost without a word."""
    unknown = sorted(set(entry) - allowed)
    if unknown:
        raise DraftError(f'draft has unknown keys: {", ".join(unknown)}')


def _approval(value) -> str:
    if value != APPROVAL:
        raise DraftError(f'draft is marked {value!r}, expected {APPROVAL!r}')
    return value


def _programme(**values) -> dict:
    return {key: values.get(key) for key in PROGRAMME_KEYS}


def _lesson(course, stage, order, ident, kind, *, programme, minutes, title, goal,
            explanation, practice, self_check=(), source) -> dict:
    return {
        'schema': SCHEMA, 'id': ident, 'course': course, 'stage': stage,
        'order': order, 'kind': kind, 'approval': APPROVAL,
        'programme': programme, 'minutes': minutes, 'title': title, 'goal': goal,
        'explanation': list(explanation), 'selfCheck': list(self_check),
        'practice': practice, 'source': source,
    }


def _entries(folder: Path, pattern: str, key: str | None):
    """`(file, stage, file body, list of entries)` for the five stage files."""
    for stage in STAGES:
        name = pattern.format(stage)
        body = _load(folder / name)
        entries = body if key is None else body.get(key)
        if not isinstance(entries, list):
            raise DraftError(f'{name}: no list of lessons')
        yield name, stage, body, entries


# ---- ukulele: a list per stage ----------------------------------------------

def read_ukulele(folder: Path):
    for name, stage, _, entries in _entries(folder, 'stage-{}.json', None):
        for order, entry in enumerate(entries, 1):
            yield name, stage, order, entry, None


def convert_ukulele(entry, stage, order, _context, source):
    _only(entry, {'id', 'kind', 'stage', 'programme', 'title', 'goal', 'text',
                  'play', 'tempo', 'pass', 'minutes', 'approval'})
    _need(entry, 'id', 'kind', 'stage', 'programme', 'title', 'goal', 'text',
          'play', 'tempo', 'pass', 'minutes', 'approval')
    _approval(entry['approval'])
    if entry['stage'] != stage:
        raise DraftError('stage differs from the file')
    kinds = {'notes': ('app', 'mic'), 'rhythm': ('app', 'mic'), 'tuner': ('app', 'mic'),
             'chord': ('self', 'self'), 'self': ('self', 'self'), 'test': ('parts', 'parts')}
    rule = entry['pass']['type']
    if rule not in kinds:
        raise DraftError(f'unknown pass type {rule!r}')
    judge, given = kinds[rule]
    tempo = entry['tempo']
    return _lesson(
        'ukulele', stage, order, entry['id'], entry['kind'],
        programme=_programme(**entry['programme']), minutes=entry['minutes'],
        title=entry['title'], goal=entry['goal'], explanation=[entry['text']],
        practice={
            'input': given,
            'tempo': None if tempo is None else {'open': tempo['start'], 'target': tempo['target']},
            'pass': {'by': judge, 'text': entry['pass']['text'], 'rule': {'type': rule}},
            'notation': 'ukulele-blocks', 'play': entry['play'],
        },
        source=source)


# ---- bass: lessons plus one test object per stage ---------------------------

def read_bass(folder: Path):
    for name, stage, body, entries in _entries(folder, 'stage-{}.json', 'lessons'):
        _approval(body.get('approval'))
        if body.get('stage', {}).get('number') != stage:
            raise DraftError(f'{name}: stage differs from the file')
        for order, entry in enumerate(entries, 1):
            yield name, stage, order, entry, 'lesson'
        if 'test' not in body:
            raise DraftError(f'{name}: no level test')
        yield name, stage, len(entries) + 1, body['test'], 'test'


def _start_target(tempo) -> dict:
    return {'open': tempo['start'], 'target': tempo['target']}


def convert_bass(entry, stage, order, kind, source):
    common = {'id', 'title', 'goal', 'pass', 'programme'}
    if kind == 'lesson':
        keys = common | {'module', 'how', 'play', 'tempo'}
    else:
        keys = common | {'parts'}
    _only(entry, keys)
    _need(entry, *sorted(keys))
    programme = entry['programme']
    _only(programme, {'name', 'day'})
    if kind == 'lesson':
        judge = {'sound': 'app', 'self': 'self'}.get(entry['pass']['by'])
        if judge is None:
            raise DraftError(f'unknown pass.by {entry["pass"]["by"]!r}')
        practice = {
            'input': 'mic' if judge == 'app' else 'self',
            'tempo': _start_target(entry['tempo']),
            'pass': {'by': judge, 'text': entry['pass']['text'], 'rule': {}},
            'notation': 'bass-bars', 'play': entry['play'], 'module': entry['module'],
        }
        explanation = [entry['how']]
    else:
        practice = {
            'input': 'parts', 'tempo': None,
            'pass': {'by': 'parts', 'text': entry['pass'], 'rule': {}},
            'notation': 'bass-bars',
            'parts': [{'title': p['title'], 'play': p['play'],
                       'tempo': _start_target(p['tempo']), 'pass': p['pass']}
                      for p in entry['parts']],
        }
        explanation = []
    return _lesson(
        'bass', stage, order, entry['id'], kind,
        programme=_programme(day=programme['day']), minutes=None,
        title=entry['title'], goal=entry['goal'], explanation=explanation,
        practice=practice, source=source)


# ---- violin: stage file with its programme ----------------------------------

def read_violin(folder: Path):
    for name, stage, body, entries in _entries(folder, 'stage-{}.json', 'lessons'):
        _approval(body.get('status'))
        for order, entry in enumerate(entries, 1):
            yield name, stage, order, entry, body['programme']


def convert_violin(entry, stage, order, programme, source):
    required = ('id', 'kind', 'stage', 'order', 'skill', 'programme', 'title', 'goal',
                'tip', 'play', 'meter', 'bpm', 'beat', 'position', 'stroke', 'pass', 'status')
    _only(entry, set(required) | {'checks', 'hand', 'startPosition', 'shifts', 'parts'})
    _need(entry, *required)
    _approval(entry['status'])
    if entry['stage'] != stage or entry['order'] != order:
        raise DraftError('stage or order differs from the file')
    low, high = str(programme['minutesPerSession']).split('-')
    judged = entry['pass']
    judge = {'notes': 'app', 'test': 'app', 'self': 'self'}.get(judged['by'])
    if judge is None:
        raise DraftError(f'unknown pass.by {judged["by"]!r}')
    tempo = judged.get('tempo', {'open': None, 'target': entry['bpm']})
    practice = {
        'input': 'mic' if judge == 'app' else 'self',
        'tempo': {'open': tempo['open'], 'target': tempo['target']},
        'pass': {'by': judge, 'text': judged['text'],
                 'rule': {k: v for k, v in judged.items() if k not in ('by', 'text', 'tempo')}},
        'notation': 'violin-line', 'play': entry['play'],
    }
    for key in ('meter', 'bpm', 'beat', 'position', 'stroke', 'skill',
                'startPosition', 'shifts', 'parts'):
        if key in entry:
            practice[key] = entry[key]
    block = entry['programme']
    return _lesson(
        'violin', stage, order, entry['id'], entry['kind'],
        programme=_programme(week=block['week'], session=block['session'],
                             sessionsPerWeek=programme['sessionsPerWeek'],
                             sessionMinutes=[int(low), int(high)]),
        minutes=None, title=entry['title'], goal=entry['goal'],
        explanation=[entry['tip']] + ([entry['hand']] if 'hand' in entry else []),
        self_check=entry.get('checks', []), practice=practice, source=source)


# ---- flute and recorder: course file holds the shared rules -----------------

def read_flute(folder: Path):
    course = _load(folder / 'course.json')
    _approval(course.get('approval'))
    for name, stage, body, entries in _entries(folder, 'stage{}.json', 'lessons'):
        if body.get('stage') != stage:
            raise DraftError(f'{name}: stage differs from the file')
        for order, entry in enumerate(entries, 1):
            yield name, stage, order, entry, course


def convert_flute(entry, stage, order, course, source):
    required = ('id', 'day', 'meter', 'tempo', 'by', 'new', 'play', 'tr', 'en')
    _only(entry, set(required) | {'type'})
    _need(entry, *required)
    kind = entry.get('type', 'lesson')
    for lang in ('tr', 'en'):
        _only(entry[lang], {'title', 'goal', 'text', 'check'})
        _need(entry[lang], 'title', 'goal', 'text')

    def both(key):
        return {lang: entry[lang][key] for lang in ('en', 'tr')}

    judge = entry['by']
    if judge not in ('app', 'self'):
        raise DraftError(f'unknown by {judge!r}')
    sentences = course['passText']
    if judge == 'app':
        text = sentences['test' if kind == 'test' else 'app'][str(stage)]
    else:
        text = sentences['self']
    self_check = []
    if 'check' in entry['en'] or 'check' in entry['tr']:
        en, tr = entry['en'].get('check'), entry['tr'].get('check')
        if isinstance(en, list) and isinstance(tr, list) and len(en) == len(tr):
            self_check = [{'en': a, 'tr': b} for a, b in zip(en, tr)]
        else:
            self_check = [both('check')]
    rule = course['passRule']
    programme = course['programme']
    return _lesson(
        'flute', stage, order, entry['id'], kind,
        programme=_programme(week=entry['day']['week'], session=entry['day']['session'],
                             sessionsPerWeek=programme['sessionsPerWeek'],
                             sessionMinutes=programme['minutes']),
        minutes=None, title=both('title'), goal=both('goal'), explanation=[both('text')],
        self_check=self_check,
        practice={
            'input': 'mic' if judge == 'app' else 'self',
            'tempo': {'open': entry['tempo'][0], 'target': entry['tempo'][1]},
            'pass': {'by': judge, 'text': text, 'rule': {} if judge == 'self' else {
                'minHeard': rule['minHeard'], 'minCorrect': rule['minCorrect'][str(stage)],
                'tempo': rule['tempo']['test' if kind == 'test' else 'app']}},
            'notation': 'flute-line', 'play': entry['play'], 'meter': entry['meter'],
            'newNotes': entry['new'],
        },
        source=source)


# ---- rhythm and hand percussion ---------------------------------------------

def read_rhythm(folder: Path):
    for name, stage, body, entries in _entries(folder, 'stage-{}.json', 'lessons'):
        _approval(body.get('approval'))
        if body.get('stage') != stage or body.get('format') != 'rhythm-draft-1':
            raise DraftError(f'{name}: stage or format differs')
        for order, entry in enumerate(entries, 1):
            yield name, stage, order, entry, body['sessionsPerWeek']


def convert_rhythm(entry, stage, order, sessions, source):
    required = ('id', 'kind', 'approval', 'title', 'goal', 'how', 'input', 'play',
                'pass', 'programme', 'minutes')
    extras = ('steps', 'silentBars', 'ownAnswer', 'echo', 'twoHands')
    _only(entry, set(required) | set(extras) | {'tempo'})
    _need(entry, *required)
    _approval(entry['approval'])
    given = {'clap': 'mic', 'tap': 'screen', 'self': 'self'}.get(entry['input'])
    judge = {'timing': 'app', 'selfCheck': 'self'}.get(entry['pass']['mode'])
    if given is None or judge is None:
        raise DraftError(f'unknown input or pass mode {entry["input"]!r}')
    tempo = entry.get('tempo')
    practice = {
        'input': given,
        'tempo': None if tempo is None else {'open': tempo['open'], 'target': tempo['target']},
        'pass': {'by': judge, 'text': entry['pass']['text'],
                 'rule': {k: v for k, v in entry['pass'].items() if k not in ('mode', 'text')}},
        'notation': 'rhythm-line', 'play': entry['play'],
    }
    practice.update({key: entry[key] for key in extras if key in entry})
    return _lesson(
        'rhythm', stage, order, entry['id'], entry['kind'],
        programme=_programme(sessionsPerWeek=sessions, **entry['programme']),
        minutes=entry['minutes'], title=entry['title'], goal=entry['goal'],
        explanation=[entry['how']], practice=practice, source=source)


# ---- reading and theory ------------------------------------------------------

def read_reading(folder: Path):
    course = _load(folder / 'course.json')
    _approval(course.get('status'))
    for name, stage, body, entries in _entries(folder, 'stage-{}.json', 'lessons'):
        if body.get('stage') != stage:
            raise DraftError(f'{name}: stage differs from the file')
        for order, entry in enumerate(entries, 1):
            yield name, stage, order, entry, course['programme']


def convert_reading(entry, stage, order, programme, source):
    required = ('id', 'kind', 'stage', 'status', 'programme', 'title', 'goal', 'text',
                'play', 'tempo', 'questions', 'pass')
    _only(entry, set(required))
    _need(entry, *required)
    _approval(entry['status'])
    if entry['stage'] != stage:
        raise DraftError('stage differs from the file')
    block = entry['programme']
    _only(block, {'week', 'session', 'minutes'})
    judged = entry['pass']
    return _lesson(
        'reading-theory', stage, order, entry['id'], entry['kind'],
        programme=_programme(week=block['week'], session=block['session'],
                             sessionsPerWeek=programme['sessionsPerWeek'],
                             sessionMinutes=programme['minutes']),
        minutes=block['minutes'], title=entry['title'], goal=entry['goal'],
        explanation=[entry['text']],
        practice={
            'input': 'screen',
            # The tempo only sets the pace of what is shown; nothing must reach it.
            'tempo': {'open': None, 'target': entry['tempo']},
            'pass': {'by': 'questions', 'text': judged['rule'],
                     'rule': {'correct': judged['correct'], 'of': judged['of']}},
            'notation': 'reading-staff', 'play': entry['play'],
            'questions': entry['questions'],
        },
        source=source)


COURSES = {
    'ukulele': (read_ukulele, convert_ukulele),
    'bass': (read_bass, convert_bass),
    'violin': (read_violin, convert_violin),
    'flute': (read_flute, convert_flute),
    'rhythm': (read_rhythm, convert_rhythm),
    'reading-theory': (read_reading, convert_reading),
}


def course_extras(course: str, folder: Path) -> dict:
    """Course-wide material the lessons point at (labels, instruments, names)."""
    if course in ('flute', 'reading-theory'):
        body = _load(folder / 'course.json')
        keep = ('instruments', 'avoidedNotes', 'labels', 'noteNamesTr', 'stages')
        return {k: body[k] for k in keep if k in body}
    if course in ('violin', 'rhythm', 'bass'):
        keep = {'violin': ('title',), 'bass': ('stage',),
                'rhythm': ('name', 'dailyRoutine', 'free')}[course]
        return {'stages': [
            {'stage': s, **{k: v for k, v in _load(folder / f'stage-{s}.json').items() if k in keep}}
            for s in STAGES]}
    return {}
