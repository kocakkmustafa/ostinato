#!/usr/bin/env python3
"""Language files and reading stamps of one new course (docs/course-factory.md).

  python3 tool/course_catalog.py uke --from DIR   # write assets/l10n/<tag>.uke.json
  python3 tool/course_catalog.py uke --stamps     # lines for review/READING.md
  python3 tool/course_catalog.py uke --count      # lessons and tests per stage
  python3 tool/course_catalog.py uke --parts      # write review/PARTS.json

English and Turkish stand in the lesson files; DIR holds one `<tag>.json` for
each of the other 12 languages, {"<English text>": "<translation>"}.
Only files of this course are written.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_message_ids as bmi  # noqa: E402

TAGS = ('ar', 'de', 'es-419', 'fr', 'hi', 'id', 'it', 'ja', 'ko', 'pl',
        'pt-BR', 'zh-Hans')


def folder(course: str, app: Path) -> Path:
    return app / 'content' / 'v1' / course


def catalogs(course: str, source: Path, app: Path) -> tuple[dict[str, str], list[str]]:
    """(tag -> file text, problems). A text the main catalog has is not repeated."""
    pairs = bmi.source_pairs(folder(course, app))
    files, problems = {}, []
    for tag in TAGS:
        main = json.loads((app / 'assets' / 'l10n' / f'{tag}.json').read_text('utf-8'))
        path = source / f'{tag}.json'
        words = json.loads(path.read_text('utf-8')) if path.is_file() else {}
        messages = {}
        for (en, _tr), mid in sorted(pairs.items(), key=lambda kv: kv[1]):
            if mid in main['messages']:
                continue
            if isinstance(words.get(en), str) and words[en].strip():
                messages[mid] = words[en]
            else:
                problems.append(f'{tag}: no translation for {en!r}')
        files[tag] = bmi.dump_catalog(
            {'schemaVersion': main['schemaVersion'], 'locale': tag, 'messages': messages})
    return files, problems


def lesson_files(course: str, app: Path) -> list[Path]:
    return sorted(folder(course, app).glob('*.json'))


def stamp(path: Path) -> str:
    """The reading record names the text it read: a changed lesson is unread."""
    return hashlib.sha256(path.read_bytes()).hexdigest()[:12]


def parts(course: str, app: Path) -> str:
    """Each lesson's parts in order: a stored pass names only the place."""
    out = {}
    for path in lesson_files(course, app):
        sections = json.loads(path.read_text('utf-8'))['practice'].get('sections') or []
        if sections:
            out[path.stem] = [
                f"{s['kind']}{'' if s.get('required', s['kind'] != 'selfCheck') else '?'} "
                f"{s['title']['en']}" for s in sections]
    return json.dumps(out, ensure_ascii=False, indent=2) + '\n'


def count(course: str, app: Path) -> dict[str, list[int]]:
    """stage -> [lessons, level tests]."""
    out: dict[str, list[int]] = {}
    for path in lesson_files(course, app):
        stage = re.match(r'^[a-z]+-(s\d)-', path.stem)
        row = out.setdefault(stage[1] if stage else '?', [0, 0])
        row[1 if '-test' in path.stem else 0] += 1
    return out


def main(argv: list[str] | None = None, app: Path = bmi.APP) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('course')
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument('--from', dest='source', type=Path)
    action.add_argument('--stamps', action='store_true')
    action.add_argument('--count', action='store_true')
    action.add_argument('--parts', action='store_true')
    args = parser.parse_args(argv)
    if not lesson_files(args.course, app):
        print(f'{args.course}: no lesson files', file=sys.stderr)
        return 1
    if args.stamps:
        for path in lesson_files(args.course, app):
            print(f'- {path.stem} {stamp(path)}')
    elif args.parts:
        target = folder(args.course, app) / 'review' / 'PARTS.json'
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(parts(args.course, app), 'utf-8')
    elif args.count:
        for stage, (lessons, tests) in sorted(count(args.course, app).items()):
            print(f'{stage}: {lessons} lessons, {tests} tests')
    else:
        files, problems = catalogs(args.course, args.source, app)
        for problem in problems:
            print(problem, file=sys.stderr)
        if problems:
            return 1
        for tag, text in files.items():
            (app / 'assets' / 'l10n' / f'{tag}.{args.course}.json').write_text(text, 'utf-8')
        print(f'wrote {len(files)} files')
    return 0


if __name__ == '__main__':
    sys.exit(main())
