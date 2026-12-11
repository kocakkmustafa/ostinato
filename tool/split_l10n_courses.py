"""YENİ-13: split the language catalogs per course (derived, never edited by hand).

A message id is the first 16 hex digits of sha256(en + NUL + tr); a lesson text
pair belongs to the course folders it is written in (content/v1/<course>/). The
14 catalogs (assets/l10n/<tag>.json) used to carry every course's lesson text.
Now an id that only lesson files spell out moves to a course file:

  assets/l10n/<tag>.<course>.json      same schema as the main catalog

  gtr, ear  shipped in 2.0: listed in pubspec.yaml, loaded lazily when the
            course opens (lib/app/app_translation_catalog.dart).
  voc, pno  2.1 source: kept in the repository, NEVER listed in pubspec.yaml.

Ownership is derived, nothing is listed by hand:
  * the id is in the lesson pairs of one or more course folders, and
  * neither half of the pair is spelled out by any other run-time source
    (lib, assets, content outside the lesson folders; same corpus rule as
    `tool/build_message_ids.py --prune`) , and
  * either every owner course is shipped-or-not alike: ids shared between a
    shipped and an unshipped course, or between gtr and ear, stay in the main
    catalog (a screen of the other course may show them).
An id owned only by voc and pno is written to both files (each file stands alone).

  en.json and tr.json stay WHOLE (surface-honesty catalog parity gate); no en/tr course files.

  python3 tool/split_l10n_courses.py            # (re)write the main + course files
  python3 tool/split_l10n_courses.py --check    # exit 1 when the files differ from the derivation
  python3 tool/split_l10n_courses.py --report   # counts only

The union (main + every course file) is the source of truth, so the command is
idempotent and also files translations written into the main catalog for a new
lesson into the right course file (tool/lesson_tool.py sync runs it).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_message_ids as bmi  # noqa: E402

APP = bmi.APP
L10N = bmi.L10N
CONTENT = APP / 'content' / 'v1'
COURSES = ('gtr', 'ear', 'voc', 'pno')
SHIPPED = ('gtr', 'ear')
# en and tr stay whole: tools/validate_surface_honesty.py ("catalog parity") wants every
# id in assets/l10n/en.json and tr.json, so only the other 12 languages are split.
WHOLE = ('en', 'tr')
TAGS = ('ar', 'de', 'en', 'es-419', 'fr', 'hi', 'id', 'it', 'ja', 'ko', 'pl',
        'pt-BR', 'tr', 'zh-Hans')


def course_ids() -> dict[str, set[str]]:
    """Message ids of the lesson text pairs of each course folder."""
    out: dict[str, set[str]] = {}
    for course in COURSES:
        pairs = bmi.source_pairs(CONTENT / course)
        out[course] = set(pairs.values())
    return out


def runtime_used_ids(table: dict[tuple[str, str], str]) -> set[str]:
    """Ids whose EN or TR half another run-time source spells out."""
    skip = {bmi.TABLE.relative_to(APP).as_posix()}
    for course in COURSES:
        for p in (CONTENT / course).glob('*.json'):
            skip.add(p.relative_to(APP).as_posix())
    runtime, _broad = bmi.build_corpora(APP, bmi._tracked_files(), skip=skip)
    return {mid for (en, tr), mid in table.items() if runtime.has(en) or runtime.has(tr)}


def owners(table: dict[tuple[str, str], str]) -> dict[str, tuple[str, ...]]:
    """id -> the course files that carry it (absent = main catalog)."""
    by_course = course_ids()
    used = runtime_used_ids(table)
    all_ids = set().union(*by_course.values())
    result: dict[str, tuple[str, ...]] = {}
    for mid in all_ids:
        if mid in used:
            continue
        cs = tuple(c for c in COURSES if mid in by_course[c])
        shipped = [c for c in cs if c in SHIPPED]
        unshipped = [c for c in cs if c not in SHIPPED]
        if len(shipped) > 1 or (shipped and unshipped):
            continue
        result[mid] = tuple(cs)
    return result


def _read(path: Path) -> dict | None:
    return json.loads(path.read_text('utf-8')) if path.exists() else None


def union(tag: str) -> dict[str, object]:
    """Every message of a locale: main catalog plus all course files."""
    messages: dict[str, object] = dict(_read(L10N / f'{tag}.json')['messages'])
    for course in COURSES:
        data = _read(L10N / f'{tag}.{course}.json')
        if data:
            messages.update(data['messages'])
    return messages


def derive(table_text: str | None = None) -> dict[Path, str]:
    """Every file the split owns, as path -> exact text."""
    table, _ = bmi.parse(table_text if table_text is not None else bmi.TABLE.read_text('utf-8'))
    home = owners(table)
    order = {mid: i for i, mid in enumerate(table.values())}
    files: dict[Path, str] = {}
    for tag in TAGS:
        main_data = _read(L10N / f'{tag}.json')
        everything = union(tag)
        # Main keeps its existing order; ids that move back/in are appended.
        main_msgs = {k: v for k, v in main_data['messages'].items() if k not in home}
        for k, v in everything.items():
            if k not in home and k not in main_msgs:
                main_msgs[k] = v
        if tag in WHOLE:
            files[L10N / f'{tag}.json'] = bmi.dump_catalog({**main_data, 'messages': everything})
            continue
        files[L10N / f'{tag}.json'] = bmi.dump_catalog({**main_data, 'messages': main_msgs})
        for course in COURSES:
            ids = sorted((k for k in everything if course in home.get(k, ())),
                         key=lambda k: (order.get(k, len(order)), k))
            msgs = {k: everything[k] for k in ids}
            files[L10N / f'{tag}.{course}.json'] = bmi.dump_catalog(
                {'schemaVersion': main_data['schemaVersion'], 'locale': tag, 'messages': msgs})
    return files


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument('--check', action='store_true')
    mode.add_argument('--report', action='store_true')
    a = ap.parse_args(argv)
    files = derive()
    if a.report:
        for course in COURSES:
            n = len(json.loads(files[L10N / f'de.{course}.json'])['messages'])
            print(f'{course}: {n} ids')
        print(f"main (de): {len(json.loads(files[L10N / 'de.json'])['messages'])} ids; en/tr whole")
        return 0
    # en/tr course files from the first split attempt are obsolete.
    obsolete = [L10N / f'{t}.{c}.json' for t in WHOLE for c in COURSES
                if (L10N / f'{t}.{c}.json').exists()]
    stale = [p for p, text in files.items()
             if not p.exists() or p.read_text('utf-8') != text]
    if a.check:
        for p in stale:
            print(f'{p.relative_to(APP)}: differs from the derivation; run tool/split_l10n_courses.py',
                  file=sys.stderr)
        for p in obsolete:
            print(f'{p.relative_to(APP)}: obsolete (en/tr stay whole)', file=sys.stderr)
        return 1 if (stale or obsolete) else 0
    for p in obsolete:
        p.unlink()
    for p in stale:
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(files[p], 'utf-8')
    print(f'wrote {len(stale)} file(s)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
