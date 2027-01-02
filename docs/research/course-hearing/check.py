#!/usr/bin/env python3
"""Proof: every unchecked guitar, ear and singing lesson and test has exactly one
line in TABLE.md, and no other lesson has one.

  python3 docs/research/course-hearing/check.py
"""
import collections
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
APP = HERE.parents[2]
sys.path.insert(0, str(APP / 'tool'))
import count_practicable as cp  # noqa: E402


def main():
    want = set()
    for course in ('gtr', 'ear', 'voc'):
        for path in (APP / 'content' / 'v1' / course).glob('*.json'):
            d = json.loads(path.read_text('utf-8'))
            if not cp.is_practicable(d):
                want.add(d['id'])
    lines = (HERE / 'TABLE.md').read_text('utf-8').splitlines()
    got = collections.Counter(m[1] for line in lines if (m := re.match(r'\| `((?:gtr|ear|voc)-[^`]+)` \|', line)))
    problems = ([f'missing: {i}' for i in sorted(want - set(got))]
                + [f'extra: {i}' for i in sorted(set(got) - want)]
                + [f'twice: {i}' for i, n in sorted(got.items()) if n > 1])
    if not want:
        problems.append('no unchecked lesson found')
    print('\n'.join(problems) or f'ok: {len(want)} unchecked lessons, one line each')
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
