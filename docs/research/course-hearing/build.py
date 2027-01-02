#!/usr/bin/env python3
"""Writes TABLE.md: one line for every guitar, ear and singing lesson and test
that the measured practice loop does not run (tool/count_practicable.py).

  python3 docs/research/course-hearing/build.py

Reads the lesson files and app_today.json (see dump_app_today.dart.txt). The
rules below are the judgement of this study; OVERRIDES holds the lessons that a
rule does not fit.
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

COURSES = ('gtr', 'ear', 'voc')

# Lessons whose test is run part by part by the voice parts screen
# (lib/app/voice/voice_parts.dart).
VOICE_PARTS = {'voc-s1-test', 'voc-s2-test', 'voc-s3-test', 'voc-s4-test',
               'voc-s2-m09-15', 'voc-s4-m16-14', 'voc-s4-m19-20', 'voc-s4-m19-21'}

WAYS = ('single note', 'rhythm', 'clap', 'screen answer', 'sung pitch', 'self-check')

PACKAGES = {
    'A': ('Nothing to build: the app already checks it', 'none'),
    'D1': ('Write the line into the lesson', 'lesson data'),
    'D2': ('Chord or barre shape, plucked string by string', 'lesson data, after a recording measurement'),
    'C1': ('Timing of strums and power-chord riffs (timing only, not the chord)', 'new code and a recording measurement'),
    'C2': ('Which chord was played', 'new code'),
    'C3': ('Hammer-on, pull-off, slide, bend, vibrato, two notes at once', 'new code'),
    'C4': ('Own improvisation: are the notes inside the given set', 'new code'),
    'C5': ('Play back what was heard (a hidden target)', 'new code'),
    'C6': ('Sung ear lessons judged by the voice reader', 'new code'),
    'C7': ('Voice reader proven for long and high notes', 'new code and a recording measurement'),
    'C8': ('Sung or tapped rhythm on one note (note starts of a voice)', 'new code and a recording measurement'),
    'C9': ('Guitar level tests: measured parts instead of own checks', 'new code'),
    'S': ('Stays a self-check', 'none'),
}

# id -> (way, package, note)
OVERRIDES = {
    'gtr-s1-m01-06': ('single note', 'D1', 'Fix one mixed order of the 12 open strings.'),
    'gtr-s2-m09-02': ('single note', 'D1', 'Part 1 is answered on screen. Part 2: fix the 7 notes on strings 6 and 5.'),
    'gtr-s2-m09-13': ('single note', 'D1', 'Reading part: write the eight-bar line. The motif part needs C5.'),
    'gtr-s4-m18-10': ('single note', 'D1', 'Write the new eight-bar line into the lesson.'),
    'gtr-s4-m18-08': ('self-check', 'S', 'The learner reads from a book of their own: the app has no line.'),
    'gtr-s2-m09-07': ('single note', 'C5', 'The note to find is heard, not shown.'),
    'gtr-s2-m09-08': ('single note', 'C5', 'The motif to play back is heard, not shown.'),
    'gtr-s2-m09-09': ('single note', 'C4', 'Own question and answer.'),
    'gtr-s3-m11-08': ('single note', 'C4', 'Own answer to a call.'),
    'gtr-s3-m11-11': ('single note', 'C4', 'Own improvisation with three notes.'),
    'gtr-s3-m13-08': ('single note', 'C4', 'Own improvisation.'),
    'gtr-s3-m13-09': ('single note', 'C4', 'Own answer to a call.'),
    'gtr-s4-m19b-16': ('single note', 'C4', 'Own improvisation; the required rests are a second check.'),
    'gtr-s3-m13-03': ('rhythm', 'C1', 'Boogie pattern: only the timing could be checked.'),
    'gtr-s4-m19b-14': ('rhythm', 'C1', 'Palm-muted power chords: only the timing could be checked.'),
    'gtr-s2-m07-09': ('single note', 'D2', 'Capo: the sounding notes are written in the lesson.'),
    'gtr-s4-m15-07': ('self-check', 'S', 'The point is finger pressure, which sound does not show.'),
    'gtr-s2-m08-09': ('self-check', 'S', 'Loosening routine without the guitar.'),
    'gtr-s3-m14-07': ('self-check', 'C2', 'Strummed shapes with a capo.'),
    'gtr-s3-m14-08': ('self-check', 'S', 'The learner writes their own chart; part 1 is answered on screen.'),
    'gtr-s3-m14-09': ('self-check', 'C2', 'Part 1 is answered on screen; part 2 plays chords.'),
    'gtr-s4-m15-05': ('self-check', 'C2', 'Part 1 is answered on screen; part 2 strums barre chords.'),
    'gtr-s4-m16-04': ('self-check', 'C2', 'Part 1 is answered on screen; part 2 strums barre chords.'),
    'ear-s2-m08-05': ('self-check', 'S', 'Sung from sheet music of the learner; the on-screen version is answered instead.'),
    'voc-s1-m01-02': ('self-check', 'S', 'Posture in front of the camera.'),
    'voc-s1-m01-03': ('self-check', 'S', 'Breathing.'),
    'voc-s1-m01-08': ('self-check', 'S', 'Room and microphone habit; no note to match.'),
    'voc-s1-m04-03': ('sung pitch', 'D1', 'One given note; the vowel changes stay own check.'),
    'voc-s1-m03-09': ('sung pitch', 'D1', 'Only step 3 (1 up to 5 and back) has notes to write; trill and slide stay own check.'),
    'voc-s2-m08-02': ('self-check', 'S', 'The point is soft against strong.'),
    'voc-s2-m08-07': ('self-check', 'S', 'The point is which word is stressed.'),
    'voc-s2-m09-12': ('self-check', 'S', 'A plan for the week.'),
    'voc-s4-m15-11': ('sung pitch', 'C4', 'The four notes depend on the person\'s own range.'),
    'voc-s4-m16-06': ('sung pitch', 'D1', 'Write the four figures.'),
    'voc-s4-m17-09': ('sung pitch', 'D1', 'Write the six figures.'),
    'voc-s4-m16-07': ('sung pitch', 'C4', 'Own two-bar call.'),
    'voc-s4-m16-08': ('sung pitch', 'C4', 'Own phrases.'),
    'voc-s4-m16-13': ('sung pitch', 'C4', 'Own phrases.'),
    'voc-s4-m19-18': ('self-check', 'S', 'Performance routine; the piece is the learner\'s choice.'),
    'voc-s4-m19-19': ('self-check', 'S', 'Singing a chosen piece from memory.'),
}

DRILL_NOTE = 'Answered on the screen today; the count of checked lessons leaves it out.'


def lesson_text(d):
    p = d['practice']
    title = d['title']['en'] if isinstance(d.get('title'), dict) else str(d.get('title'))
    task = (p.get('task') or {}).get('en', '')
    first = re.split(r'(?<=[.?!])\s', task, maxsplit=1)[0]
    if len(first) > 110:
        first = first[:107].rsplit(' ', 1)[0] + '...'
    return f'{title}: {first}'.replace('|', '/')


def checks_today(d, t):
    parts = []
    if t['availability'] == 'tuner':
        parts.append('tuner')
    if t['drillReady']:
        parts.append('screen answers (drill)')
    if t['sections']:
        required = [s for s in t['sections'] if not s.endswith('?')]
        if required:
            parts.append('test in parts: ' + ', '.join(sorted(set(required))))
    if d['id'] in VOICE_PARTS:
        parts.append('sung pitch, part by part')
    elif t['voice'] in ('line', 'echo', 'read'):
        long, short, _, onset = t['notes']
        if onset and not long + short:
            pass  # judgeVoiceRhythm gives no verdict
        elif short == 0:
            parts.append('sung pitch, low voices only (all notes long)')
        else:
            parts.append(f'sung pitch; {long} long notes for low voices only')
    return '; '.join(parts) or 'nothing'


def has_notes(seq):
    """Written notes in a line; chord names and power chords (A7, E5) are labels."""
    line = seq.replace(' swing', '')
    if '+' in line or re.search(r'[A-G][#b♯♭]?\d/[A-G]', line):
        return True
    try:
        return 'pitch' in cp.parse_score(line, power_chord_labels=True)
    except cp.ScoreError:
        return bool(re.search(r'[A-G][#b♯♭]?[1-4](?![0-9])', line))


def judge_rule(d, t):
    """(way, package, note) of one unchecked lesson."""
    i = d['id']
    course = i.split('-')[0]
    p = d['practice']
    m = p['measurement']
    seq = p.get('sequence') or ''
    task = (p.get('task') or {}).get('en', '')
    if i in OVERRIDES:
        return OVERRIDES[i]
    if set(m) == {'D'}:
        return ('screen answer', 'A', DRILL_NOTE)
    if t['availability'] == 'tuner':
        return ('single note', 'A', 'The tuner checks each string.')
    if set(m) == {'Ö'}:
        return ('self-check', 'S', 'Nothing is played or sung to listen to.')
    if course == 'voc' and t['drillReady'] and not t['voice']:
        return ('screen answer', 'A', 'Answered on the screen today; the other part is an own check.')
    if course == 'gtr':
        if t['sections']:
            return ('self-check', 'C9', 'All parts of this test are own checks today.')
        if 'K' in m:
            return ('self-check', 'S', 'Posture and hand position: sound does not show them.')
        if 'A4' in p['engineSteps'] and re.search(r'\d+/\d+( swing)?[,:]', seq) and not has_notes(seq):
            return ('rhythm', 'C1', 'Only the timing could be checked; strum onsets are not shown by a test.')
        if cp.TECHNIQUE.search(seq) or '+' in seq:
            return ('single note', 'C3', 'The way a note is joined or doubled is the point of the lesson.')
        if 'A4' in p['engineSteps']:
            if re.search(r'pluck', task, re.I):
                return ('single note', 'D2', 'The plucked strings can be written as a line; ringing strings are not measured.')
            return ('self-check', 'C2', 'Chord strums and changes; the learner counts.')
    if course == 'ear':
        if t['sections']:
            if 'clap' in t['sections']:
                return ('clap', 'A', 'Clapping and on-screen parts decide the test; sung parts are own checks.')
            return ('screen answer', 'A', 'On-screen parts decide the test; the sung part is an own check.')
        if 'A5' in p['engineSteps']:
            return ('sung pitch', 'C6', 'The on-screen alternative is checked; the singing is not.'
                    if t['drillReady'] else 'Singing is not checked.')
    if course == 'voc':
        if 'K' in m:
            return ('self-check', 'S', 'Posture in front of the camera.')
        if i in VOICE_PARTS:
            return ('sung pitch', 'C7', 'Parts compare the sung notes; verdicts only where the reader is proven.')
        v = t['voice']
        if v in ('measure', 'hums', 'speaking'):
            return ('self-check', 'S', 'The person\'s own pitch is taken; there is no note to match.')
        if v == 'slides':
            return ('self-check', 'S', 'Slides without given notes; the screen only hints at a break.')
        long, short, _, onset = t['notes']
        if v in ('line', 'echo', 'read'):
            if onset and not long + short:
                return ('rhythm', 'C8', 'When a voice starts a note is not measured, so no verdict is given.')
            return ('sung pitch', 'C7', 'Compared today; no verdict where the note is not proven.')
    raise SystemExit(f'no rule for {i}: add it to OVERRIDES')


def main():
    today = {x['id']: x for x in json.loads((HERE / 'app_today.json').read_text('utf-8'))}
    rows = []
    for course in COURSES:
        for path in sorted((APP / 'content' / 'v1' / course).glob('*.json')):
            d = json.loads(path.read_text('utf-8'))
            if cp.is_practicable(d):
                continue
            t = today[d['id']]
            way, package, note = judge_rule(d, t)
            rows.append((d['id'], lesson_text(d), checks_today(d, t), way, package, note))

    out = ['# Unchecked guitar, ear and singing lessons and tests', '',
           'Written by `build.py`; do not edit by hand. Read `REPORT.md` first. '
           'A package letter is explained in the table at the end.', '',
           '| Lesson | What is played or sung | The app checks today | Way | Package | Note |',
           '|---|---|---|---|---|---|']
    out += [f'| `{r[0]}` | {r[1]} | {r[2]} | {r[3]} | {r[4]} | {r[5]} |' for r in rows]

    def count(keyed):
        c = collections.Counter(keyed(r) for r in rows)
        return c

    by = count(lambda r: (r[0][:3], r[3]))
    out += ['', '## Counts per way', '', '| Way | gtr | ear | voc | all |', '|---|---|---|---|---|']
    for way in WAYS:
        n = [by[(c, way)] for c in COURSES]
        out.append(f'| {way} | {n[0]} | {n[1]} | {n[2]} | {sum(n)} |')
    totals = [sum(1 for r in rows if r[0].startswith(c)) for c in COURSES]
    out.append(f'| total | {totals[0]} | {totals[1]} | {totals[2]} | {len(rows)} |')

    nothing = [sum(1 for r in rows if r[0].startswith(c) and r[2] == 'nothing') for c in COURSES]
    out += ['', f'Lessons with no check of any kind today: gtr {nothing[0]}, ear {nothing[1]}, '
            f'voc {nothing[2]}, all {sum(nothing)}.', '', '## Work packages', '',
            '| Package | What | Needs | gtr | ear | voc | all |', '|---|---|---|---|---|---|---|']
    pk = count(lambda r: (r[0][:3], r[4]))
    for key, (what, needs) in PACKAGES.items():
        n = [pk[(c, key)] for c in COURSES]
        out.append(f'| {key} | {what} | {needs} | {n[0]} | {n[1]} | {n[2]} | {sum(n)} |')
    (HERE / 'TABLE.md').write_text('\n'.join(out) + '\n', 'utf-8')


if __name__ == '__main__':
    main()
