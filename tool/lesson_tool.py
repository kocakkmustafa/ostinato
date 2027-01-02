#!/usr/bin/env python3
"""YENİ-11: the lesson authoring tool — one source, one command, every number follows.

Before: adding one lesson meant editing ~9 places by hand (lesson file, plan table
row, module and level heading counts, counts.v1.json, 70-motor tables, the expected
counts in lesson_counts_test, the integrity manifest, the message-id table).

Now the lesson spec (a small JSON) is the only thing you write:

  python3 tool/lesson_tool.py new SPEC.json     # lesson file + plan row + heading counts, then sync
  python3 tool/lesson_tool.py sync              # regenerate every derived file
  python3 tool/lesson_tool.py check             # every derived file must equal what sync writes
  python3 tool/lesson_tool.py evidence <id> --sha <HEAD>   # six proofs, bound to one SHA

Derived (never edited by hand): docs/v1-curriculum/counts.v1.json, the lesson/test numbers in the 14 store listings (docs/store/listing*.json),
content/meta/lesson_counts.v1.json (read by test/lesson_counts_test.dart),
the derived tables and totals of 70-motor-bagimliligi.md, the guitar integrity
manifest (dart generator) and the message-id table (build_message_ids.py --add).
Spec format: see SPEC_FIELDS below and docs/v1-curriculum/90-ders-yazim-kilavuzu.md §4.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import re
import subprocess
import sys
from pathlib import Path

TOOL = Path(__file__).resolve().parent
APP = TOOL.parent


def _load(name: str):
    spec = importlib.util.spec_from_file_location(name, TOOL / f'{name}.py')
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


lint = _load('curriculum_lint')
counting = _load('count_lessons')

SPEC_FIELDS = ('id title_en title_tr goal_en goal_tr task_en task_tr measure steps refs minutes '
               'explanation common_errors adaptation (opt: drill_type drill_count drill_params '
               'min_correct brief legacy)').split()
DOC70 = 'docs/v1-curriculum/70-motor-bagimliligi.md'
PIN = 'docs/v1-curriculum/counts.v1.json'
EXPECTED = 'content/meta/lesson_counts.v1.json'
COURSE_FILES = lint.COURSE_FILES
LOCALES = ['en', 'tr']


class ToolError(ValueError):
    pass


# ---------------------------------------------------------------- plan + lesson file

def _plan_path(root: Path, course: str) -> Path:
    return root / 'docs' / 'v1-curriculum' / COURSE_FILES[course]


def _bump(line: str, delta: int) -> str:
    return re.sub(r'\((\d+)([^)]*)\)\s*$', lambda m: f'({int(m[1]) + delta}{m[2]})', line)


def add_lesson(root: Path, s: dict) -> list[str]:
    """Write the lesson file and the plan row, bump the two heading counts."""
    lid = s['id']
    m = lint.ID_RE.match(lid)
    if not m or 'test' in lid:
        raise ToolError(f'{lid!r}: only module lessons (<course>-s<n>-mNN-NN) are added with this tool')
    course, level, mod, branch, num = m[1], int(m[2]), m[3], m[4] or '', int(m[5])
    if course not in COURSE_FILES:
        raise ToolError(f'unknown course {course}')
    lessons = lint.load(root / 'docs' / 'v1-curriculum')
    if any(x.id == lid for x in lessons):
        raise ToolError(f'{lid} already exists')
    here = [x for x in lessons if x.course == course and x.level == level and x.module == f'm{mod}{branch}']
    if not here:
        raise ToolError(f'module m{mod}{branch} of s{level} not found in the plan')
    if num != len(here) + 1:
        raise ToolError(f'{lid}: next free number in this module is {len(here) + 1:02d}')
    words = [w for w in lint._banned_words(s)]
    if words:
        raise ToolError(f'use "different note", not {words!r} (guide §2.1)')
    for k in ('title_en', 'title_tr', 'goal_en', 'goal_tr', 'task_en', 'task_tr', 'measure', 'steps',
              'explanation', 'common_errors', 'adaptation', 'minutes'):
        if not s.get(k):
            raise ToolError(f'spec misses {k}')

    plan_file = _plan_path(root, course)
    lines = plan_file.read_text('utf-8').splitlines()
    mod_re = re.compile(rf'^### M{mod}{branch.upper()} ')
    lvl_re = re.compile(rf'^## S{level} — ')
    start = next(i for i, l in enumerate(lines) if mod_re.match(l))
    end = start + 1
    while end < len(lines) and not lines[end].startswith(('## ', '### ')):
        end += 1
    last_row = max(i for i in range(start, end) if lines[i].startswith('| ' + here[-1].id + ' '))
    row = (f"| {lid} | {s['title_en']} / {s['title_tr']} | {s['goal_tr']} | {s['task_tr']} | "
           f"{s['measure']} | {s['steps']} | {s.get('refs', '—')} | {s.get('legacy_row', '—')} |")
    lines.insert(last_row + 1, row)
    lines[start] = _bump(lines[start], 1)
    li = next(i for i, l in enumerate(lines) if lvl_re.match(l))
    lines[li] = _bump(lines[li], 1)
    plan_file.write_text('\n'.join(lines) + '\n', 'utf-8')

    row_obj = next(x for x in lint.load(root / 'docs' / 'v1-curriculum') if x.id == lid)
    body = _lesson_body(s, row_obj)
    out = root / 'content' / 'v1' / course / f'{lid}.json'
    out.write_text(json.dumps(body, ensure_ascii=False, indent=2) + '\n', 'utf-8')
    try:
        lint.check_content(lint.load(root / 'docs' / 'v1-curriculum'), root / 'content' / 'v1')
    except lint.LintError as e:
        raise ToolError(str(e))
    return [str(plan_file.relative_to(root)), str(out.relative_to(root))]


# 3rd-person possessive vowel by how the number's last word is read (YENİ-56).
# After a consonant: -i/-ı/-u/-ü; after a vowel (iki, altı, yedi, yirmi, elli): -si/-sı/-su/-sü.
_POSS_UNITS = {1: 'i', 2: 'si', 3: 'ü', 4: 'ü', 5: 'i', 6: 'sı', 7: 'si', 8: 'i', 9: 'u'}
_POSS_TENS = {1: 'u', 2: 'si', 3: 'u', 4: 'ı', 5: 'si', 6: 'ı', 7: 'i', 8: 'i', 9: 'ı'}


def tr_poss(n: int) -> str:
    """'7' -> "7'si": number + apostrophe + possessive suffix for the last spoken word (0..999)."""
    if not 0 <= n <= 999:
        raise ValueError(f'tr_poss supports 0..999, got {n}')
    if n % 10:
        suf = _POSS_UNITS[n % 10]
    elif n % 100:
        suf = _POSS_TENS[n // 10 % 10]
    elif n:
        suf = 'ü'  # yüz
    else:
        suf = 'ı'  # sıfır
    return f"{n}'{suf}"


def _lesson_body(s: dict, row) -> dict:
    metered = any(c.startswith('M') for c in row.measure)
    refs = [r for r in row.refs if r in lint.REF and r != '—']
    kinds = refs or (['S'] if metered else [])
    brief = s.get('brief') or {
        'en': 'No reference audio.' if not kinds else 'Reference sound to be synthesised.',
        'tr': 'Referans ses yok.' if not kinds else 'Sentezlenecek referans ses.'}
    practice: dict = {'measurement': list(row.measure), 'engineSteps': list(row.steps),
                      'task': {'en': s['task_en'], 'tr': s['task_tr']}}
    if s.get('drill_type'):
        count = int(s.get('drill_count', 8))
        need = int(s.get('min_correct', max(1, count - 1)))
        practice['pass'] = {'levelDefault': False, 'text': {
            'en': f'At least {need} of {count} answers correct.',
            'tr': f'{count} cevabın en az {tr_poss(need)} doğru.'}, 'minCorrect': need}
        practice['drill'] = {'type': s['drill_type'], 'count': count, 'params': s.get('drill_params', {})}
    else:
        practice['pass'] = {'levelDefault': True}
    body = {
        'id': row.id,
        'title': {'en': s['title_en'], 'tr': s['title_tr']},
        'goal': {'en': s['goal_en'], 'tr': s['goal_tr']},
        'explanation': s['explanation'],
        'referenceAudio': {'kinds': kinds, 'brief': brief},
        'practice': practice,
        'fallback': row.gate,
        'safety': sorted(lint.COURSE_SAFETY[row.course] | (set(row.refs) & lint.SAFETY)),
        'prerequisites': s.get('prerequisites', []),
        'selfCheck': s.get('self_check', []),
        'commonErrors': s['common_errors'],
        'adaptation': s['adaptation'],
    }
    if s.get('legacy'):
        body['legacy'] = s['legacy']
    body['minutes'] = int(s['minutes'])
    body['expertPending'] = True
    return body


# ---------------------------------------------------------------- derived files

def _lessons(root: Path):
    return lint.load(root / 'docs' / 'v1-curriculum')


def pin_text(root: Path) -> str:
    return json.dumps(lint.counts(_lessons(root)), ensure_ascii=False, indent=2) + '\n'


def expected_counts(root: Path) -> dict:
    """What test/lesson_counts_test.dart expects: per shipped course, lessons and tests."""
    courses = counting.shipped_courses((root / 'pubspec.yaml').read_text('utf-8'))
    per: dict[str, dict] = {}
    for c in courses:
        n, t, bad = counting.count_course(root / 'content' / 'v1' / c)
        if bad:
            raise ToolError('; '.join(bad))
        per[c] = {'lessons': n, 'tests': t}
    return {'_comment': 'Generated by tool/lesson_tool.py sync; never edit by hand.', 'courses': per}


def expected_text(root: Path) -> str:
    return json.dumps(expected_counts(root), ensure_ascii=False, indent=2) + '\n'


def _fill(line: str, values: list[int], dash: int = 5) -> str:
    """Replace the first number (or dash) of each cell after the label; a zero in the
    first `dash` columns is written as a dash, as the hand-written tables do."""
    cells = line.strip().strip('|').split('|')
    for i, v in enumerate(values):
        text = '—' if v == 0 and i < dash else str(v)
        cells[1 + i] = re.sub(r'\d+|—', text, cells[1 + i], count=1)
    return '|' + '|'.join(cells) + '|'


def doc70_text(root: Path) -> str:
    path = root / DOC70
    text = path.read_text('utf-8')
    lessons = _lessons(root)
    c = lint.counts(lessons)
    total = c['lessons']['total']
    order = lint.STEP_ORDER + ['A7']
    held = {s: {k: sum(1 for x in lessons if x.course == k and x.gate == 'held' and s in x.steps)
                for k in lint.COURSES} for s in order}
    out = []
    section = ''
    for line in text.splitlines():
        if line.startswith('# Motor bağımlılık özeti'):
            line = re.sub(r'\d+ ders\)', f'{total} ders)', line)
        elif line.startswith('"Bağlı" = '):
            line = re.sub(r'satır toplamı \d+', f'satır toplamı {total}', line)
        elif line.startswith('## 1.'):
            section = '1'
        elif line.startswith('## 2.'):
            section = '2'
        elif line.startswith('## 3.'):
            section = '3'
        elif line.startswith('## 4.'):
            section = '4'
        elif line.startswith('|'):
            first = line.strip('|').split('|')[0].strip()
            vals = lambda d: [d[k] for k in lint.COURSES] + [d['total']]  # noqa: E731
            m = re.match(r'^(A\d?p?)\b', first)
            if section == '1' and m and m[1] in order and ' — ' in first:
                line = _fill(line, vals(c['dependsOn'][m[1]]) + [sum(held[m[1]].values())])
            elif section == '1' and m and m[1] in order:
                line = _fill(line, vals(c['opensAt'][m[1]]))
            elif section == '1' and first == '**Toplam**':
                line = _fill(line, vals(c['lessons']))
            elif section == '2':
                n = re.match(r'^(?:Yalnız |\+ )(A\d?p?)$', first)
                if n:
                    line = _fill(line, vals(c['measuredWhenReady'][n[1]]))
            elif section == '3' and m and m[1] in order and m[1] != 'A6p':
                dep = c['dependsOn'][m[1]]['total']
                h = sum(held[m[1]].values())
                line = _fill(line, [dep, dep - h, h], dash=0)
        elif section == '3' and line.startswith('**Yalnız öz-kontrolle'):
            f = c['fallback']
            hb = c['heldByCourse']
            line = re.sub(r'\d+ dersin \*\*\d+(\'[a-zıiuü]+)\*\*', lambda m: f"{total} dersin **{c['shippableWithoutEngine']}{m[1]}**", line, count=1)
            line = re.sub(r'\d+ `M` dersi Ö', f"{f['selfCheck']} `M` dersi Ö", line)
            line = re.sub(r'\d+ D/Ö dersi', f"{f['noEngine']} D/Ö dersi", line)
            line = re.sub(r'\d+ K dersi', f"{f['camera']} K dersi", line)
            line = re.sub(r'\d+ `M~` dersi', f"{f['experimental']} `M~` dersi", line)
            line = re.sub(r'\d+ `M!` dersi \(gitar \d+, ses \d+, piyano \d+, kulak \d+\)',
                          f"{f['held']} `M!` dersi (gitar {hb['gtr']}, ses {hb['voc']}, piyano {hb['pno']}, kulak {hb['ear']})", line)
        out.append(line)
    return '\n'.join(out) + '\n'


def _store():
    spec = importlib.util.spec_from_file_location('validate_store_listing_counts', APP / 'tools' / 'validate_store_listing_counts.py')
    mod = importlib.util.module_from_spec(spec)
    sys.modules['validate_store_listing_counts'] = mod
    sys.path.insert(0, str(APP / 'tools'))
    spec.loader.exec_module(mod)
    return mod


def _measured(root: Path) -> dict:
    exp = expected_counts(root)['courses']
    level1 = {}
    for c in exp:
        n = t = 0
        for f in sorted((root / 'content' / 'v1' / c).glob(f'{c}-s1-*.json')):
            if counting.TEST_FILE.search(f.name):
                t += 1
            else:
                n += 1
        level1[c] = (n, t)
    return {'total': (sum(v['lessons'] for v in exp.values()), sum(v['tests'] for v in exp.values())),
            'courses': {c: (v['lessons'], v['tests']) for c, v in exp.items()}, 'level1': level1, 'problems': []}


def store_listing_texts(root: Path) -> dict[Path, str]:
    """The 14 store listings with their lesson/test numbers brought to the measured counts.

    Only the first numbers of the sequenced fields are replaced, in place, and only when
    the old number is within the gate's near band (a different structure is left to a
    human). The result must pass tools/validate_store_listing_counts.py."""
    vs = _store()
    measured = _measured(root)
    seqs = vs.expected_sequences(measured)
    out: dict[Path, str] = {}
    store_dir = root / 'docs' / 'store'
    if not store_dir.is_dir():
        return out
    for path in (store_dir / 'listing.json', *sorted(store_dir.glob('listing.*.json'))):
        listing = json.loads(path.read_text('utf-8'))
        for (block, name), kind in vs.SEQUENCED.items():
            holder = listing if block is None else listing.get(block, {})
            text = holder.get(name)
            if not isinstance(text, str):
                continue
            expected = seqs[kind]
            matches = [m for m in re.finditer(r'\d+', text) if int(m[0]) >= vs.MIN_CLAIM]
            pieces, last, i = [], 0, 0
            for new in expected:
                # first later number equal to the expected one, or (for big ones) inside the gate's near band
                while i < len(matches):
                    old = int(matches[i][0])
                    if old == new or (new >= vs.NEAR_MIN_EXPECTED and abs(old - new) <= vs.NEAR):
                        break
                    i += 1
                else:
                    raise ToolError(f'{path.name}: {name}: no number near {new}; edit by hand')
                m = matches[i]
                pieces += [text[last:m.start()], str(new)]
                last = m.end()
                i += 1
            new_text = ''.join(pieces) + text[last:]
            holder[name] = vs.pl_plural_fix(new_text) if path.name == 'listing.pl.json' else new_text
        lang = 'en' if path.name == 'listing.json' else path.name[len('listing.'):-len('.json')]
        errors = vs.check_listing(listing, measured, lang)
        if errors:
            raise ToolError('\n'.join(errors))
        out[path] = json.dumps(listing, ensure_ascii=False, indent=2) + '\n'
    return out


def sync(root: Path, manifest: bool = True, message_ids: bool = True) -> None:
    lessons = _lessons(root)
    lint.check_content(lessons, root / 'content' / 'v1')
    (root / PIN).write_text(pin_text(root), 'utf-8')
    (root / EXPECTED).write_text(expected_text(root), 'utf-8')
    (root / DOC70).write_text(doc70_text(root), 'utf-8')
    for path, text in store_listing_texts(root).items():
        if path.read_text('utf-8') != text:
            path.write_text(text, 'utf-8')
    if message_ids:
        _run(root, ['python3', 'tool/build_message_ids.py', '--add', 'content/v1'])
        # YENİ-13: file the lesson text into the per-course language files (12 languages; en/tr stay whole)
        _run(root, ['python3', 'tool/split_l10n_courses.py'])
    if manifest:
        _run(root, ['dart', 'tool/build_guitar_integrity_manifest.dart', '--write'])


def _run(root: Path, cmd: list[str]) -> str:
    r = subprocess.run(cmd, cwd=root, capture_output=True, text=True)
    if r.returncode:
        raise ToolError(f'{" ".join(cmd)} failed:\n{r.stdout}{r.stderr}')
    return r.stdout


def check(root: Path, manifest: bool = False, message_ids: bool = False) -> list[str]:
    problems: list[str] = []
    try:
        lessons = _lessons(root)
        lint.check_content(lessons, root / 'content' / 'v1')
    except lint.LintError as e:
        return str(e).splitlines()
    for rel, want in ((PIN, pin_text(root)), (EXPECTED, expected_text(root)), (DOC70, doc70_text(root))):
        p = root / rel
        if not p.exists() or p.read_text('utf-8') != want:
            name = {PIN: 'counts.v1.json', EXPECTED: 'lesson_counts.v1.json', DOC70: '70-motor tables'}[rel]
            problems.append(f'{rel}: stale ({name}); run `python3 tool/lesson_tool.py sync`')
    try:
        for path, text in store_listing_texts(root).items():
            if path.read_text('utf-8') != text:
                problems.append(f'{path.relative_to(root)}: store listing numbers stale; run sync')
    except ToolError as e:
        problems.append(f'store listing: {e}')
    if message_ids:
        out = _run(root, ['python3', 'tool/build_message_ids.py', '--pending', 'content/v1'])
        new = json.loads(out).get('newIds') or {}
        if new:
            problems.append(f'message ids: {len(new)} lesson text pair(s) not in the table; run sync')
        try:
            _run(root, ['python3', 'tool/split_l10n_courses.py', '--check'])
        except ToolError as e:
            problems.append(f'l10n course files stale; run sync\n{e}')
    if manifest:
        try:
            _run(root, ['dart', 'tool/build_guitar_integrity_manifest.dart', '--check'])
        except ToolError as e:
            problems.append(str(e))
    return problems


# ---------------------------------------------------------------- evidence

def _free_stages(root: Path) -> dict[str, list[str]]:
    src = (root / 'lib' / 'app' / 'course_access.dart').read_text('utf-8')
    block = src[src.index('ostinatoV1FreeStages'):]
    block = block[:block.index('};')]
    # A course behind a switch (`if (ostinatoVoiceAvailable) 'voc': ...`) counts
    # only when that switch is on in the release policy.
    policy = (root / 'lib' / 'app' / 'ostinato_release_policy.dart').read_text('utf-8')

    def behind(m: re.Match) -> str:
        return m[2] if re.search(rf'const bool {m[1]} = true;', policy) else ''
    block = re.sub(r'^\s*if \((\w+)\)(.*)$', behind, block, flags=re.M)
    return {m[1]: re.findall(r"'(s\d+)'", m[2]) for m in re.finditer(r"'(\w+)':\s*\{([^}]*)\}", block)}


def _drill_types(root: Path) -> set[str] | None:
    p = root / 'lib' / 'app' / 'curriculum' / 'v1_lesson.dart'
    if not p.exists():
        return None
    src = p.read_text('utf-8')
    block = src[src.index('static const Set<String> types = {'):]
    return set(re.findall(r"'([a-z_]+)'", block[:block.index('};')]))


def _pairs(v, acc=None):
    acc = [] if acc is None else acc
    if isinstance(v, dict):
        if set(v) == {'en', 'tr'} and all(isinstance(x, str) for x in v.values()):
            acc.append((v['en'], v['tr']))
        else:
            for x in v.values():
                _pairs(x, acc)
    elif isinstance(v, list):
        for x in v:
            _pairs(x, acc)
    return acc


def head_sha(root: Path) -> tuple[str, bool]:
    sha = _run(root, ['git', 'rev-parse', 'HEAD']).strip()
    dirty = bool(_run(root, ['git', 'status', '--porcelain', '--', 'content', 'docs', 'lib', 'tool', 'assets']).strip())
    return sha, dirty


def evidence(root: Path, lid: str, sha: str) -> dict:
    m = lint.ID_RE.match(lid)
    if not m:
        raise ToolError(f'bad id {lid}')
    course, stage = m[1], f's{m[2]}'
    path = root / 'content' / 'v1' / course / f'{lid}.json'
    body = json.loads(path.read_text('utf-8'))
    lessons = _lessons(root)
    row = next(x for x in lessons if x.id == lid)
    exp = json.loads((root / EXPECTED).read_text('utf-8'))['courses'].get(course)
    on_disk = counting.count_course(root / 'content' / 'v1' / course)[:2]
    ids = [x.id for x in lessons if x.course == course and x.level == row.level and x.module == row.module]
    free = _free_stages(root).get(course, [])
    drill = (body.get('practice') or {}).get('drill') or {}
    types = _drill_types(root)
    pairs = _pairs(body)
    table_p = root / 'lib' / 'app' / 'app_message_ids.dart'
    table = table_p.read_text('utf-8') if table_p.exists() else None
    mids = [hashlib.sha256((en + '\0' + tr).encode()).hexdigest()[:16] for en, tr in pairs]
    banned = lint._banned_words(body)
    proofs = {
            'count': {'course': course, 'expected': exp, 'onDisk': {'lessons': on_disk[0], 'tests': on_disk[1]},
                      'matches': exp == {'lessons': on_disk[0], 'tests': on_disk[1]}, 'planRows': len([x for x in lessons if x.course == course])},
            'access': {'availability': 'held' if body['fallback'] == 'held' else 'open',
                       'fallback': body['fallback'], 'prerequisites': body['prerequisites'],
                       'defaultPredecessor': ids[ids.index(lid) - 1] if ids.index(lid) else None},
            'practice': {'measurement': body['practice']['measurement'], 'engineSteps': body['practice']['engineSteps'],
                         'drill': drill.get('type'), 'drillCount': drill.get('count'),
                         'drillTypeKnown': None if types is None or not drill else drill.get('type') in types},
            'entitlement': {'stage': stage, 'freeStages': free, 'free': stage in free},
            'label': {'pairs': len(pairs), 'ids': mids,
                      'registered': None if table is None else sum(1 for i in mids if i in table)},
            'language': {'locales': LOCALES, 'complete': all(en.strip() and tr.strip() for en, tr in pairs),
                         'bannedWords': banned},
    }
    p = proofs
    p['count']['ok'] = bool(p['count']['matches']) and f'{lid}.json' in [f.name for f in (root / 'content' / 'v1' / course).glob('*.json')]
    p['access']['ok'] = p['access']['availability'] in ('open', 'held')
    p['practice']['ok'] = p['practice']['drillTypeKnown'] is not False and bool(p['practice']['measurement'])
    p['entitlement']['ok'] = course in _free_stages(root)
    p['label']['ok'] = p['label']['registered'] in (None, len(mids))
    p['language']['ok'] = bool(p['language']['complete']) and not banned
    return {'lesson': lid, 'sha': sha, 'ok': all(v['ok'] for v in p.values()), 'proofs': p}


def added_lessons(root: Path, base: str) -> list[str]:
    out = _run(root, ['git', 'diff', '--name-only', '--diff-filter=A', f'{base}...HEAD', '--', 'content/v1'])
    return sorted(Path(f).stem for f in out.splitlines() if re.fullmatch(r'content/v1/[a-z]+/[a-z]+-s\d-.*\.json', f)
                  and Path(f).parent.name not in lint.NEW_COURSES)


# ---------------------------------------------------------------- CLI

def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    n = sub.add_parser('new', help='add a lesson from a spec JSON, then sync')
    n.add_argument('spec')
    n.add_argument('--no-sync', action='store_true')
    sub.add_parser('sync')
    sub.add_parser('check')
    e = sub.add_parser('evidence')
    e.add_argument('id', nargs='?', help='lesson id (omit with --added-since)')
    e.add_argument('--added-since', metavar='REF', help='run for every lesson file added since REF (CI)')
    e.add_argument('--sha', required=True, help='the candidate SHA; must equal HEAD and the tree must be clean')
    a = ap.parse_args(argv)
    try:
        if a.cmd == 'new':
            changed = add_lesson(APP, json.loads(Path(a.spec).read_text('utf-8')))
            print('\n'.join(changed))
            if not a.no_sync:
                sync(APP)
            tot = sum(c['lessons'] + c['tests'] for c in expected_counts(APP)['courses'].values())
            print(f'lessons+tests now {tot}: set _pinnedLessonsPlusTests in test/lesson_counts_test.dart to {tot}')
        elif a.cmd == 'sync':
            sync(APP)
        elif a.cmd == 'check':
            problems = check(APP, manifest=True, message_ids=True)
            print('\n'.join(problems) or 'ok')
            return 1 if problems else 0
        else:
            head, dirty = head_sha(APP)
            if a.sha != head or dirty:
                raise ToolError(f'candidate {a.sha} is not HEAD {head} or the tree is dirty; commit first')
            ids = added_lessons(APP, a.added_since) if a.added_since else [a.id]
            if not ids or ids == [None]:
                print(f'evidence: no lesson added since {a.added_since}; nothing to prove' if a.added_since
                      else 'SORUN: give a lesson id or --added-since', file=sys.stderr if not a.added_since else sys.stdout)
                return 0 if a.added_since else 1
            bad = 0
            for lid in ids:
                ev = evidence(APP, lid, head)
                print(json.dumps(ev, ensure_ascii=False, indent=2))
                bad += 0 if ev['ok'] else 1
            return 1 if bad else 0
    except (ToolError, OSError, KeyError, json.JSONDecodeError) as err:
        print(f'SORUN: {err}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
