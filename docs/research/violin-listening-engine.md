# Violin listening engine: sources, measurements, limits

Written 2027-01-02. Code: `packages/ostinato_audio/lib/violin.dart` (engine only:
no lesson, screen or switch uses it). Measured with
`packages/ostinato_audio/tool/violin_eval.dart`.

## Recordings

| Source | Link | Licence | Read |
|---|---|---|---|
| TinySOL 5.0 (Cella, Ghisi, Lostanlen, Lévy, Fineberg, Maresz; Ircam recordings), archive `TinySOL.tar.gz`, md5 `1d8c04ab80842cf186313bd8e468452e` | https://zenodo.org/records/3685331 | CC BY 4.0 | 2027-01-02 |

284 violin notes, bowed normally (`ordinario`), three loudness steps. No recording
is in the repository. The University of Iowa samples, named in the plan, were
**not used**: their site could not be reached from the machine that measured.

## What was measured

Notes (284), clean signal:

| Measure | Result |
|---|---|
| Note read (a value in cents, nearest the named note) | 281 of 284; 3 answered "unsteady" (the three recordings of E6 on the second string) |
| Reading against the named note, cents | 5th percentile -5.5, median 1.9, 95th 8.7 |
| Same recording played 20 cents higher: error of the difference | median 0.1, 95th 1.0, largest 2.1 cents |
| One held note gives exactly one start | 250 of 284 |
| Further starts on held notes | 52 "from silence", 4 "bow change", 23 "note change" (all on the three E6 recordings above) |

The second row is not an accuracy figure: nobody measured how in tune the players
were. The third shows that a change of pitch is read to about 2 cents.

Joins **made by cutting two recorded notes together** (not played as a phrase):

| Join | Cases | Found as |
|---|---|---|
| New stroke, new note | 279 | bow change 123, from silence 87, note change 44, slide 1, missed 24 |
| New stroke, same note | 282 | bow change 128, from silence 64, missed 90 |
| New note under one bow (20 ms crossfade) | 279 | note change 267, from silence 7, bow change 2, missed 3 |

So a new stroke is recognised as a stroke in about 7 of 10 cases, and a slurred
new note as a note change in about 95 of 100.

Phone condition (the same recordings with a 120 Hz high-pass and noise 30 dB
under the signal): 281 of 284 read, the same 3 "unsteady"; cents 5th -5.5,
median 1.9, 95th 8.8; shift error median 0.1, 95th 1.0, largest 2.1; exactly one
start on 246 of 284 held notes (57 "from silence", 4 "bow change", 23 "note
change"); new stroke and new note: bow change 129, from silence 84, note change
38, missed 28; same note again: 139, 65, missed 77, note change 1; slur: note
change 266, from silence 8, bow change 2, missed 3. This is a simulation, not a phone.

Made-up signals (`test/violin_test.dart`): pitch within 3 cents from G3 to D6,
vibrato read as its centre, a slide of a quarter second told from a finger change.

## Limits reached

- **A bow change is not reliable enough to judge a learner by.** About 3 in 10
  made-up same-note strokes are missed. A very smooth real change, with no loss
  of level, cannot be heard at all.
- On one high note and string (E6 on the second) the pitch jumps between E6 and
  E7: no value in cents is given, and false note changes are reported. The voice
  line's repair for such jumps is kept to that line by its own test.
- A dip counts as a bow turning only when the sound also loses its period, or
  falls by 18 dB. Without that rule vibrato on held notes gave hundreds of false
  bow changes.
- "From silence" appears again inside very soft notes that fade and return.
- One slide is reported once, with the note where it lands. A slide slower than
  about 1.7 semitones a second can look like resting on the notes between, and is
  then reported in pieces.
- Slurred notes shorter than about 120 ms may be lost or reported as a slide; a
  fast trill can give no event at all.
- A stroke too short for a note (under about 90 ms) is reported without a note.
  With very wide, fast vibrato (half a semitone at 7.5 a second, made-up signal)
  no note is given either.
- A slide shorter than about 100 ms is reported as a note change. Slides were
  measured on made-up signals only: the recordings hold none.
- One violin alone, one string at a time. Double stops are not handled.
- Bow noise, bow hold and tone quality are not judged.
- Nothing is decided about how many cents count as in tune: that belongs to the
  lessons.
- Offline: the engine reads a finished buffer. Speed on a phone was not measured.

## Only a real violin shows (pre-release check)

With a phone about one metre away, in an ordinary room: play open strings and a
first-position scale slurred, then with separate strokes, then two slides. The
cents shown must follow a tuner, each stroke must be found once, a slur must not
count as a stroke.
