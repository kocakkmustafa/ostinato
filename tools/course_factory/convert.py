#!/usr/bin/env python3
"""Turn the course drafts into staging lesson files, lint and count them.

  python3 tools/course_factory/convert.py                 # drafts of this tree
  python3 tools/course_factory/convert.py --drafts DIR    # DIR/<course>/...
  python3 tools/course_factory/convert.py --ref ukulele=origin/... --ref ...

Writes `<out>/<course>/<id>.json`, `<out>/<course>/course.json`,
`<out>/REPORT.md` and `<out>/SENTENCES.md`. Exit 1 when a lesson is not
converted or a lint fault is found; each is named in the report.
"""
from __future__ import annotations

import argparse
import io
import json
import shutil
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

import lesson_shape as shape
import readers

HERE = Path(__file__).resolve().parent
APP = HERE.parents[1]
DRAFTS = 'docs/course-drafts'
MARK = '.course-factory-staging'


def convert_course(course: str, folder: Path) -> tuple[list[dict], list[str]]:
    """The converted lessons and, for each one that is not, why."""
    read, convert = readers.COURSES[course]
    lessons, skipped = [], []
    try:
        for name, stage, order, entry, context in read(folder):
            ident = entry.get('id') if isinstance(entry, dict) else None
            try:
                lessons.append(convert(entry, stage, order, context,
                                       {'file': name, 'index': order}))
            except readers.DraftError as error:
                skipped.append(f'{ident or f"{name} #{order}"}: {error}')
            except (KeyError, IndexError, TypeError, ValueError, AttributeError) as error:
                skipped.append(f'{ident or f"{name} #{order}"}: unexpected shape '
                               f'({type(error).__name__}: {error})')
    except (readers.DraftError, KeyError, IndexError, TypeError, AttributeError) as error:
        # The rest of the course cannot be read: say so instead of going on.
        skipped.append(f'{course}: reading stopped: {error}')
    skipped += [f'{course}: {name} is not read' for name in readers.unread_files(course, folder)]
    return lessons, skipped


def export_ref(course: str, ref: str, into: Path) -> Path:
    """The draft folder of `course` as it is at `ref`, copied below `into`."""
    path = f'{DRAFTS}/{course}'
    done = subprocess.run(['git', 'archive', ref, '--', path], cwd=APP,
                          capture_output=True)
    if done.returncode:
        raise SystemExit(f'{course}: cannot read {ref}: {done.stderr.decode().strip()}')
    with tarfile.open(fileobj=io.BytesIO(done.stdout)) as tar:
        tar.extractall(into, filter='data')
    return into / path


def _dump(path: Path, value) -> None:
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def _prepare(out: Path) -> None:
    """Empty `out`, but only a folder this tool made before (or a new one)."""
    if out.exists():
        if any(out.iterdir()) and not (out / MARK).is_file():
            raise SystemExit(f'{out} is not empty and was not made by this tool')
        shutil.rmtree(out)
    out.mkdir(parents=True)
    (out / MARK).write_text('', encoding='utf-8')


def report(results: dict[str, dict]) -> str:
    lines = ['# Course factory report', '',
             '| Course | Converted | Lessons | Tests | Per stage 0-4 | By app | By self '
             '| By questions | By parts | Not converted | Lint faults |',
             '|---|---|---|---|---|---|---|---|---|---|---|']
    for course, result in results.items():
        counted = result['count']
        per = ' / '.join(str(s['lessons'] + s['tests']) for s in counted['stages'].values())
        judged = counted['judged']
        lines.append(
            f'| {course} | {counted["lessons"] + counted["tests"]} | {counted["lessons"]} '
            f'| {counted["tests"]} | {per} | {judged["app"]} | {judged["self"]} '
            f'| {judged["questions"]} | {judged["parts"]} | {len(result["skipped"])} '
            f'| {len(result["faults"])} |')
    for title, key in (('Not converted', 'skipped'), ('Lint faults', 'faults')):
        lines += ['', f'## {title}', '']
        found = [f'- {course}: {line}' for course, r in results.items() for line in r[key]]
        lines += found or ['None.']
    return '\n'.join(lines) + '\n'


def sentence_list(results: dict[str, dict]) -> str:
    lines = ['# Sentences of the converted lessons: NOT APPROVED', '',
             'Copied from the drafts; the converter writes no sentence of its own.']
    for course, result in results.items():
        lines += ['', f'## {course}', '', '| First in | English | Turkish |', '|---|---|---|']
        for row in shape.sentences(result['lessons'], result['extras']):
            cells = [row['id'], row['en'], row['tr']]
            lines.append('| ' + ' | '.join(c.replace('|', '\\|').replace('\n', ' ')
                                           for c in cells) + ' |')
    return '\n'.join(lines) + '\n'


def run(folders: dict[str, Path], out: Path) -> dict[str, dict]:
    _prepare(out)
    results = {}
    for course, folder in folders.items():
        lessons, skipped = convert_course(course, folder)
        faults = shape.lint_course(lessons)
        # A file is named after its id, so a bad or repeated id is not written.
        target = out / course
        target.mkdir()
        written = set()
        for lesson in lessons:
            ident = str(lesson['id'])
            if shape.ID_RE.match(ident) and ident not in written:
                _dump(target / f'{ident}.json', lesson)
                written.add(ident)
        extras = {}
        try:
            extras = readers.course_extras(course, folder)
            _dump(target / 'course.json',
                  {'course': course, 'approval': shape.APPROVAL, **extras})
        except (readers.DraftError, KeyError) as error:
            skipped.append(f'{course}: course file not written: {error}')
        results[course] = {'lessons': lessons, 'skipped': skipped, 'faults': faults,
                           'extras': extras, 'count': shape.count(lessons)}
    (out / 'REPORT.md').write_text(report(results), encoding='utf-8')
    (out / 'SENTENCES.md').write_text(sentence_list(results), encoding='utf-8')
    return results


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--drafts', type=Path, default=APP / DRAFTS,
                        help='folder that holds one folder per course')
    parser.add_argument('--ref', action='append', default=[], metavar='COURSE=REF',
                        help='read one course from a git ref instead')
    parser.add_argument('--course', action='append', choices=list(readers.COURSES),
                        help='only these courses (default: all six)')
    parser.add_argument('--out', type=Path, default=HERE / 'staging')
    args = parser.parse_args(argv)

    refs = dict(item.split('=', 1) for item in args.ref)
    unknown = sorted(set(refs) - set(readers.COURSES))
    if unknown:
        parser.error(f'unknown course in --ref: {", ".join(unknown)}')
    with tempfile.TemporaryDirectory() as temp:
        folders = {
            course: export_ref(course, refs[course], Path(temp)) if course in refs
            else args.drafts / course
            for course in args.course or readers.COURSES
        }
        results = run(folders, args.out)
    text = (args.out / 'REPORT.md').read_text(encoding='utf-8')
    print(text, end='')
    return 1 if any(r['skipped'] or r['faults'] for r in results.values()) else 0


if __name__ == '__main__':
    sys.exit(main())
