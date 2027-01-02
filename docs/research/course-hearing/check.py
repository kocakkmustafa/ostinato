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
    clapping = set()  # lessons with a clapping block or a required clapping part
    for course in ('gtr', 'ear', 'voc'):
        for path in (APP / 'content' / 'v1' / course).glob('*.json'):
            d = json.loads(path.read_text('utf-8'))
            if not cp.is_practicable(d):
                want.add(d['id'])
            p = d['practice']
            if p.get('clap') or any(s.get('kind') == 'clap' and s.get('required', True) for s in p.get('sections') or []):
                clapping.add(d['id'])
    lines = (HERE / 'TABLE.md').read_text('utf-8').splitlines()
    got = collections.Counter(m[1] for line in lines if (m := re.match(r'\| `((?:gtr|ear|voc)-[^`]+)` \|', line)))
    problems = ([f'missing: {i}' for i in sorted(want - set(got))]
                + [f'extra: {i}' for i in sorted(set(got) - want)]
                + [f'twice: {i}' for i, n in sorted(got.items()) if n > 1])
    problems += [f'way "clap" without a clapping part: {m[1]}' for line in lines
                 if (m := re.match(r'\| `([^`]+)` \|', line)) and line.split('|')[4].strip() == 'clap'
                 and m[1] not in clapping]
    # The report's count of singing lessons with only long written notes.
    today = json.loads((HERE / 'app_today.json').read_text('utf-8'))
    long_only = sum(1 for x in today if x['id'].startswith('voc-') and x['voice'] in ('line', 'echo', 'read')
                    and x['notes'][0] and not x['notes'][1] and not x['notes'][2])
    said = re.search(r'In (\d+) singing\s+lessons', (HERE / 'REPORT.md').read_text('utf-8'))
    if not said or int(said[1]) != long_only:
        problems.append(f'REPORT.md says {said[1] if said else "no number of"} singing lessons with only long notes, '
                        f'app_today.json gives {long_only}')
    if not want:
        problems.append('no unchecked lesson found')
    print('\n'.join(problems) or f'ok: {len(want)} unchecked lessons, one line each')
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
