"""The one lesson shape of the course factory, and the lint and count for it.

A staging lesson is one JSON file. Key names follow `content/v1/` where the
drafts have the content (`id`, `title`, `goal`, `explanation`, `selfCheck`,
`practice.tempo.open/target`, `minutes`). What the drafts cannot supply
(reference audio, safety codes, engine steps, fallback) is not invented here.
"""
from __future__ import annotations

import re

SCHEMA = 'ostinato-lesson-staging/1'
APPROVAL = 'NOT APPROVED'
STAGES = (0, 1, 2, 3, 4)
LANGS = ('en', 'tr')
KINDS = ('lesson', 'test')
# How the result is judged. `parts`: a level test whose parts carry their own rule.
JUDGES = ('app', 'self', 'questions', 'parts')
INPUTS = ('mic', 'screen', 'self', 'parts')

KEYS = ('schema', 'id', 'course', 'stage', 'order', 'kind', 'approval', 'programme',
        'minutes', 'title', 'goal', 'explanation', 'selfCheck', 'practice', 'source')
PROGRAMME_KEYS = ('week', 'session', 'day', 'block', 'sessionsPerWeek', 'sessionMinutes')
ID_RE = re.compile(r'^[a-z]+-s([0-4])-(?:m\d{2}-)?(?:\d{2}|test)$')


def is_text(value) -> bool:
    return (isinstance(value, dict) and sorted(value) == sorted(LANGS)
            and all(isinstance(value[k], str) and value[k].strip() for k in LANGS))


def _whole(value, low: int) -> bool:
    return type(value) is int and value >= low


def lint_lesson(lesson: dict) -> list[str]:
    """Every fault of one staging lesson; an empty list means it passes."""
    faults = []
    missing = [k for k in KEYS if k not in lesson]
    extra = [k for k in lesson if k not in KEYS]
    if missing or extra:
        return [f'keys: missing {missing}, unknown {extra}']
    if lesson['schema'] != SCHEMA:
        faults.append(f'schema is {lesson["schema"]!r}')
    if lesson['approval'] != APPROVAL:
        faults.append('approval is not NOT APPROVED')
    if lesson['kind'] not in KINDS:
        faults.append(f'kind {lesson["kind"]!r}')
    if lesson['stage'] not in STAGES:
        faults.append(f'stage {lesson["stage"]!r}')
    match = ID_RE.match(str(lesson['id']))
    if not match:
        faults.append(f'id {lesson["id"]!r}')
    elif int(match.group(1)) != lesson['stage']:
        faults.append('stage of the id and of the lesson differ')
    elif lesson['id'].endswith('-test') and lesson['kind'] != 'test':
        faults.append('a test id on a lesson')
    if not _whole(lesson['order'], 1):
        faults.append('order')

    programme = lesson['programme']
    if sorted(programme) != sorted(PROGRAMME_KEYS):
        faults.append('programme keys')
    else:
        for key in ('week', 'session', 'day', 'sessionsPerWeek'):
            if programme[key] is not None and not _whole(programme[key], 1):
                faults.append(f'programme.{key} {programme[key]!r}')
        block = programme['block']
        if block is not None and not (isinstance(block, str) and block.strip()):
            faults.append(f'programme.block {block!r}')
        if programme['day'] is None and programme['week'] is None:
            faults.append('programme has neither week nor day')
        span = programme['sessionMinutes']
        if span is not None and not (len(span) == 2 and _whole(span[0], 1)
                                     and _whole(span[1], span[0])):
            faults.append(f'programme.sessionMinutes {span!r}')
    if lesson['minutes'] is not None and not _whole(lesson['minutes'], 1):
        faults.append(f'minutes {lesson["minutes"]!r}')

    for key in ('title', 'goal'):
        if not is_text(lesson[key]):
            faults.append(f'{key} needs en and tr')
    for key in ('explanation', 'selfCheck'):
        if not all(is_text(t) for t in lesson[key]):
            faults.append(f'{key} needs en and tr in every line')
    if not lesson['explanation'] and lesson['kind'] == 'lesson':
        faults.append('a lesson without explanation')

    faults += _lint_practice(lesson['practice'], lesson['kind'])
    return faults


def _lint_tempo(tempo) -> list[str]:
    if tempo is None:
        return []
    if sorted(tempo) != ['open', 'target']:
        return ['tempo keys']
    low, high = tempo['open'], tempo['target']
    if low is not None and not _whole(low, 1):
        return [f'tempo.open {low!r}']
    if not _whole(high, 1) or (low is not None and low > high):
        return [f'tempo {low!r} to {high!r}']
    return []


def _lint_practice(practice: dict, kind: str) -> list[str]:
    faults = _lint_tempo(practice.get('tempo'))
    if practice.get('input') not in INPUTS:
        faults.append(f'practice.input {practice.get("input")!r}')
    judged = practice.get('pass', {})
    if judged.get('by') not in JUDGES:
        faults.append(f'pass.by {judged.get("by")!r}')
    if not is_text(judged.get('text')):
        faults.append('pass.text needs en and tr')
    if judged.get('by') == 'parts' and kind != 'test':
        faults.append('only a test is judged by parts')
    if not practice.get('notation'):
        faults.append('practice.notation')
    parts = practice.get('parts', [])
    if not (practice.get('play') or parts or practice.get('questions')):
        faults.append('nothing to play or answer')
    for number, part in enumerate(parts, 1):
        if not is_text(part.get('title')):
            faults.append(f'part {number}: title needs en and tr')
        faults += [f'part {number}: {f}' for f in _lint_tempo(part.get('tempo'))]
        if 'pass' in part and not is_text(part['pass'].get('text')):
            faults.append(f'part {number}: pass text needs en and tr')
    return faults


def lint_course(lessons: list[dict]) -> list[str]:
    """Faults across one course: ids, order, stages and level tests."""
    faults = []
    seen = set()
    for lesson in lessons:
        faults += [f'{lesson.get("id")}: {f}' for f in lint_lesson(lesson)]
        if lesson.get('id') in seen:
            faults.append(f'{lesson["id"]}: id used twice')
        seen.add(lesson.get('id'))
    for stage in STAGES:
        inside = [x for x in lessons if x.get('stage') == stage]
        if not inside:
            faults.append(f'stage {stage}: no lesson')
            continue
        orders = [x.get('order') for x in inside]
        if orders != list(range(1, len(inside) + 1)):
            faults.append(f'stage {stage}: order is not 1..{len(inside)}')
        tests = [i for i, x in enumerate(inside) if x.get('kind') == 'test']
        # Stage 0 is the entry stage; a draft may leave it without a test.
        if len(tests) > 1 or (stage > 0 and not tests):
            faults.append(f'stage {stage}: {len(tests)} level tests')
        elif tests and tests[0] != len(inside) - 1:
            faults.append(f'stage {stage}: the level test is not last')
    return faults


def count(lessons: list[dict]) -> dict:
    """Lessons and tests per stage, and how the lessons are judged."""
    stages = {str(s): {'lessons': 0, 'tests': 0} for s in STAGES}
    judged = {j: 0 for j in JUDGES}
    for lesson in lessons:
        stages[str(lesson['stage'])]['tests' if lesson['kind'] == 'test' else 'lessons'] += 1
        judged[lesson['practice']['pass']['by']] += 1
    return {
        'lessons': sum(s['lessons'] for s in stages.values()),
        'tests': sum(s['tests'] for s in stages.values()),
        'stages': stages,
        'judged': judged,
    }


def sentences(lessons: list[dict], extras: dict | None = None) -> list[dict]:
    """Every sentence a person would read, once, in the order it appears."""
    found: dict[tuple[str, str], dict] = {}

    def walk(value, where: str) -> None:
        if is_text(value):
            found.setdefault((value['en'], value['tr']), {'id': where, **value})
        elif isinstance(value, dict):
            for child in value.values():
                walk(child, where)
        elif isinstance(value, list):
            for child in value:
                walk(child, where)

    for lesson in lessons:
        walk(lesson, lesson['id'])
    walk(extras or {}, 'course.json')
    return list(found.values())
