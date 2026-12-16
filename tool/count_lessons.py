"""OST-180 (karar H-19): the one lesson count, from the repository.

  python3 tool/count_lessons.py            # human line per course + total
  python3 tool/count_lessons.py --json     # the same, machine readable
  python3 tool/count_lessons.py --practicable  # plus the practicable count (YENİ-43,
                                           # tool/count_practicable.py)

"Lesson" = a lesson file of the course catalogue the user can open
(content/v1/<course>/<id>.json) WITHOUT the level tests; the level tests
(`<course>-s<n>-test.json`, `<course>-s4-test-a|b.json`) are counted
separately: "N ders + M test". The "My path" journey steps are not lessons.

Only the courses that ship are counted: the ones listed in the `flutter:
assets:` block of pubspec.yaml as `content/v1/<course>/`. Voice (`voc`) and
piano (`pno`) lesson files stay in the repository for 2.x but are not shipped
and are not counted. Every file must carry the id of its own name (a copied
or renamed file fails here); the runtime loader's acceptance of the same
files is proved by test/lesson_counts_test.dart.

The output ends with the source commit (git rev-parse HEAD) so a store text
or the README can say which tree the number was measured on.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

APP = Path(__file__).resolve().parents[1]
TEST_FILE = re.compile(r'-test(-[ab])?\.json$')
COURSE_ASSET = re.compile(r'^\s*-\s+content/v1/([a-z]+)/\s*$')


def shipped_courses(pubspec: str) -> list[str]:
    """Courses named in pubspec.yaml assets as content/v1/<course>/."""
    return [m[1] for line in pubspec.splitlines() if (m := COURSE_ASSET.match(line))]


def count_course(folder: Path) -> tuple[int, int, list[str]]:
    """(lessons, tests, problems) of one course folder."""
    lessons = tests = 0
    problems: list[str] = []
    if not folder.is_dir():
        return 0, 0, [f'{folder.name}: course folder missing']
    for path in sorted(folder.glob('*.json')):
        try:
            data = json.loads(path.read_text('utf-8'))
        except (OSError, ValueError) as e:
            problems.append(f'{path.name}: not readable ({e})')
            continue
        lesson_id = data.get('id') if isinstance(data, dict) else None
        if lesson_id != path.stem:
            problems.append(f'{path.name}: id is {lesson_id!r}, expected {path.stem!r}')
            continue
        if TEST_FILE.search(path.name):
            tests += 1
        else:
            lessons += 1
    return lessons, tests, problems


def source_commit() -> str:
    """HEAD, with `-dirty` when the tree differs (the number is then not the commit's)."""
    try:
        head = subprocess.run(
            ['git', '-C', str(APP), 'rev-parse', 'HEAD'],
            capture_output=True, text=True, check=True,
        ).stdout.strip()
        status = subprocess.run(
            ['git', '-C', str(APP), 'status', '--porcelain', '--', 'content', 'pubspec.yaml'],
            capture_output=True, text=True, check=True,
        ).stdout.strip()
        return head + ('-dirty' if status else '')
    except (OSError, subprocess.CalledProcessError):
        return 'unknown'


def measure() -> dict:
    try:
        courses = shipped_courses((APP / 'pubspec.yaml').read_text('utf-8'))
    except OSError as e:
        courses = []
        print(f'SORUN: pubspec.yaml not readable ({e.strerror})', file=sys.stderr)
    per_course: dict[str, dict[str, int]] = {}
    problems: list[str] = []
    for course in courses:
        lessons, tests, bad = count_course(APP / 'content' / 'v1' / course)
        per_course[course] = {'lessons': lessons, 'tests': tests}
        problems += [f'{course}/{p}' for p in bad]
    return {
        'courses': per_course,
        'total': {
            'lessons': sum(c['lessons'] for c in per_course.values()),
            'tests': sum(c['tests'] for c in per_course.values()),
        },
        'problems': problems,
        'sourceCommit': source_commit(),
    }


def main(argv: list[str]) -> int:
    result = measure()
    if '--practicable' in argv:
        import importlib.util
        spec = importlib.util.spec_from_file_location(
            'count_practicable', Path(__file__).with_name('count_practicable.py'))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        practicable = mod.measure()
        if '--json' in argv:
            result = {**result, 'practicable': practicable['courses']}
        else:
            for course, c in result['courses'].items():
                print(f"{course}: {c['lessons']} ders + {c['tests']} test")
            t = result['total']
            print(f"toplam: {t['lessons']} ders + {t['tests']} test · SHA {result['sourceCommit']}")
            print('\n'.join(mod.format_human(practicable)))
            for p in result['problems']:
                print(f'SORUN: {p}', file=sys.stderr)
            return 1 if result['problems'] or not result['courses'] else 0
    if '--json' in argv:
        json.dump(result, sys.stdout, ensure_ascii=False, indent=2)
        sys.stdout.write('\n')
    else:
        for course, c in result['courses'].items():
            print(f"{course}: {c['lessons']} ders + {c['tests']} test")
        t = result['total']
        print(f"toplam: {t['lessons']} ders + {t['tests']} test · SHA {result['sourceCommit']}")
        for p in result['problems']:
            print(f'SORUN: {p}', file=sys.stderr)
    return 1 if result['problems'] or not result['courses'] else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
