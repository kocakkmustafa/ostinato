"""metrics.py <rows.jsonl> : the table of LIMITS.md. Classes and limits are fixed there."""
import json
import random
import sys
from collections import Counter

rows = [json.loads(x) for x in open(sys.argv[1])]
notes = [r for r in rows if r['kind'] == 'note']
noise = [r for r in rows if r['kind'] == 'noise']


def height(m):
    return 'low' if m < 52 else 'middle' if m < 64 else 'high'


def length(s):
    return 'short' if s < .5 else 'long'


def folded(r):
    c = (r['ours'] - r['ref']) * 100
    return (c + 600) % 1200 - 600


def q95(v):
    v = sorted(v)
    return v[min(len(v) - 1, int(.95 * len(v)))]


def is_heard(r):
    return r['heard'] >= 2 and r['heard'] >= r['all'] / 3


skipped = Counter()
groups = {}
for r in notes:
    if r['seconds'] < .25:
        skipped[r['condition'], 'under 0.25 s'] += 1
    elif r['ref'] is None or r['refVoiced'] < .8:
        skipped[r['condition'], 'no reference'] += 1
    else:
        for key in ((height(r['ref']), length(r['seconds'])), ('all', 'all')):
            groups.setdefault((r['condition'], *key), []).append(r)

rng = random.Random(157)
failed = False
shown, few = 0, []
print(f"{'condition':9} {'height':7} {'length':6} notes singers heard%  p50   p95  95%upper octave%  too far at 25/30/35/40/50 (%)  verdict")
for key in sorted(groups):
    g = groups[key]
    ok = [r for r in g if is_heard(r)]
    singers = sorted({r['singer'] for r in g})
    err = [abs(folded(r)) for r in ok]
    if not err:
        print(*key, len(g), 'nothing heard')
        failed = True
        continue
    by = {s: [abs(folded(r)) for r in ok if r['singer'] == s] for s in singers}
    boots = []
    for _ in range(1000):
        v = [e for s in rng.choices(singers, k=len(singers)) for e in by[s]]
        if v:
            boots.append(q95(v))
    upper = sorted(boots)[int(.975 * len(boots))]
    octave = 100 * sum(abs(r['ours'] - r['ref']) > 6 for r in ok) / len(ok)
    far = [100 * sum(e > t for e in err) / len(err) for t in (25, 30, 35, 40, 50)]
    share = 100 * len(ok) / len(g)
    if len(g) < 50 or len(singers) < 5:
        verdict = 'not shown (too few)'
        few.append(' '.join(key))
    else:
        shown += 1
        bad = [n for n, wrong in (('1', q95(err) > 15), ('2', share < 80)) if wrong]
        verdict = 'fails ' + ','.join(bad) if bad else 'holds 1,2'
        failed |= bool(bad)
        verdict += '; T stays: ' + (','.join(str(t) for t, f in zip((25, 30, 35, 40, 50), far) if f <= 2) or 'none')
    print(f"{key[0]:9} {key[1]:7} {key[2]:6} {len(g):5} {len(singers):7} {share:6.1f} {sorted(err)[len(err) // 2]:5.1f} {q95(err):6.1f} {upper:7.1f} {octave:7.1f}   "
          + '/'.join(f'{f:.1f}' for f in far) + f'   {verdict}')
print('left out:', {' '.join(k): v for k, v in sorted(skipped.items())})
judged = sum(r['judged'] for r in noise)
failed |= judged > 0
print('no voice:', judged, 'of', sum(r['notes'] for r in noise), 'notes judged', [(r['noise'], r['level'], r['judged']) for r in noise if r['judged']])
print('not shown:', ', '.join(few) or 'none')
print('RESULT:', 'at least one limit fails' if failed else 'nothing shown, too few notes' if shown == 0 else 'limits 1 to 3 hold in the shown classes')
